use strict;
#use warnings;
use utf8;
use open ":utf8";
use CGI::Cookie;
use IO::Handle ();
use Cwd ();
use Digest::SHA qw(hmac_sha256_hex sha256_hex);
use List::Util qw/max min any/;
use Fcntl qw(:DEFAULT :flock);
use Errno qw(EEXIST);
use File::Copy qw/move/;
use File::Basename qw/dirname/;
use File::Spec ();
use Encode qw/encode decode/;
use IO::Compress::Zip;
use IO::Uncompress::Unzip;
use Time::Local qw/timelocal/;

### サブルーチン #####################################################################################
our %statusCode = (
  400 => '400 Bad Request',
  401 => '401 Unauthorized',
  404 => '404 Not Found',
  403 => '403 Forbidden',
  409 => '409 Conflict',
  410 => '410 Gone',
  429 => '429 Too Many Requests',
  500 => '500 Internal Server Error',
  502 => '502 Bad Gateway',
  503 => '503 Service Unavailable',
);

### 案内画面 --------------------------------------------------
sub info {
  our $header = shift;
  our $message = shift;
  require $set::lib_info;
  exit;
}

### JSON --------------------------------------------------
sub infoJson {
  require JSON::PP;
  our $type = shift;
  our $message = shift;
  our $data = shift;
  $message =~ s/"/\\\"/g;
  my $code;
  $message =~ s/^([0-9]{3}):/$code = $1; ''/e;
  if($code){
    if($statusCode{$code}){ print "Status: $statusCode{$code}\n"; }
    else { print "Status: $code\n"; }
  }
  print "Content-type: text/javascript; charset=utf-8\n\n";
  print '{"result":"'.$type.'","message":"'.$message.'","data":'
    .(defined $data ? JSON::PP->new->canonical(1)->encode( $data ) : 'null')
    .'}';
  exit;
}

### JSファイル --------------------------------------------------
sub printJS {
  my $mode = shift;
  print "Content-type: text/javascript; charset=utf-8\n";
  print "Cache-Control: public, max-age=604800\n";
  print "\n";
  print "// ytsheet JS output mode:$mode \n\n";
  if($mode eq 'consts' && $set::lib_js_consts){
    require $set::lib_js_consts;
  }
  exit;
}

### エラー画面 --------------------------------------------------
sub error {
  our $message = shift;
  our $isError = 1;
  if($::in{mode} =~ /^(?:json|make|save)$/){
    infoJson('error',$message =~ s/<br>/ /gr);
  }
  else {
    info('エラー',$message);
  }
}

### ファイル名取得／パスorアカウント必要時 --------------------------------------------------
sub authSheet {
  open (my $FH, '<', $set::passfile) or die;
  while (my $line = <$FH>) {
    if(index($line, "$_[0]<") == 0){ #まずID照会
      close($FH);
      my ($id, $pass, $file, $type) = (split /<>/, $line)[0..3];
      if ( (!$pass) # パス不要
        || (&verifyCrypt($_[1], $pass)) # パス一致
        || ($pass eq "[$_[2]]") # 編集権アカウント一致
        || ($set::masterkey && $_[1] eq $set::masterkey) # 管理者パス一致
        || isMasterAccount($_[2]) # 管理者アカウント一致
      ) {
        my $user;
        if($pass =~ /^\[(.+?)\]$/){ $user =$1; }
        return ($file, $type, $user);
      }
      return 0; #ID一致かつパス不一致
    }
  }
  close($FH);
  return 0;
}
### ファイル名取得／パスorアカウント不要時 --------------------------------------------------
sub findSheet {
  open (my $FH, '<', $set::passfile) or die;
  while (my $line  = <$FH>) {
    if(index($line, "$_[0]<") == 0){
      close($FH);
      my ($id, $pass, $file, $type) = (split /<>/, $line)[0..3];
      my $user;
      if($pass =~ /^\[(.+?)\]$/){ $file = '_'.$1.'/'.$file; $user = $1; }
      else { $file = 'anonymous/'.$file; }
      return ($file, $type, $user);
    }
  }
  close($FH);
  return 0;
}
### ファイルロック／更新 --------------------------------------------------
sub withLock {
  my ($filePath, $code, $onError) = @_;
  $onError //= \&error;

  sysopen my $LOCK, "$filePath.lock", O_RDWR | O_CREAT
    or return $onError->('500:ロックファイルのオープンに失敗しました。');
  flock($LOCK, LOCK_EX)
    or return $onError->('500:ファイルのロックに失敗しました。');

  $code->();

  close($LOCK);
}
sub overwriteFile {
  my ($filePath, $code, $createMode, $onError) = @_;
  $onError //= \&error;
  withLock($filePath, sub {
    my $message = overwriteLockedFile($filePath, $code, $createMode);
    $onError->($message) if $message;
  }, $onError);
}

# 呼び出し側で対象ファイルのロックを取得しておく。
sub overwriteLockedFile {
  my ($filePath, $code, $createMode) = @_;
  # 元のファイルを開き、置換後に引き継ぐ権限を取得する。
  sysopen my $READ, $filePath, O_RDONLY | O_CREAT, $createMode // 0666
    or return "500:ファイルのオープンに失敗しました。//subroutine".__LINE__;
  my @stat = stat($READ);
  return '500:ファイルの権限を確認できませんでした。' unless @stat;
  my $mode = $stat[2] & 0777;
  # 書き込み中の一時ファイルは所有者だけが読み書きできるようにする。
  my $tmpfile;
  my $WRITE;
  while (1) {
    $tmpfile = dirname($filePath)."/tmp_".randomId(16);
    last if sysopen $WRITE, $tmpfile, O_WRONLY | O_EXCL | O_CREAT, 0600;
    return '500:一時ファイルを作成できませんでした。' unless $! == EEXIST;
  }
  # 呼び出し側から返されたエラーは一時ファイルを破棄して伝える。
  my $returnValue = $code->($READ, $WRITE);
  close($READ);
  my $closed = close($WRITE);
  if(($returnValue // '') =~ /^[0-9]{3}:/){
    unlink $tmpfile;
    return $returnValue;
  }
  # 保存（一時ファイルから上書き差替）
  if(!$closed || !chmod($mode, $tmpfile) || !rename($tmpfile, $filePath)){
    unlink $tmpfile;
    return '500:ファイルを保存できませんでした。';
  }
  return;
}
sub appendFile {
  my ($filePath, $code, $createMode) = @_;
  withLock($filePath, sub {
    # ファイルオープン
    sysopen my $WRITE, $filePath, O_WRONLY | O_APPEND | O_CREAT, $createMode // 0666
      or error "500:ファイルのオープンに失敗しました。//subroutine".__LINE__;
    # 処理
    $code->($WRITE);
    close($WRITE) or error('500:ファイルを保存できませんでした。');
  });
}
### typeによって各ファイル・ディレクトリを変更 --------------------------------------------------
sub changeFileByType {
  my $type = shift;
  if($type && exists $set::lib_type{$type}){
    return if exists $set::lib_type{chara};
    $set::lib_type{chara}{listFile} = $set::listfile;
    $set::lib_type{chara}{dataDir}  = $set::char_dir;
    $set::lib_type{chara}{edit}     = $set::lib_edit_char;
    $set::lib_type{chara}{calc}     = $set::lib_calc_char;
    $set::lib_type{chara}{view}     = $set::lib_view_char;
    $set::lib_type{chara}{list}     = $set::lib_list_char;
    $set::lib_type{chara}{skin}     = $set::skin_sheet;

    $set::listfile      = $set::lib_type{$type}{listFile};
    $set::char_dir      = $set::lib_type{$type}{dataDir};
    $set::lib_edit_char = $set::lib_type{$type}{edit};
    $set::lib_calc_char = $set::lib_type{$type}{calc};
    $set::lib_view_char = $set::lib_type{$type}{view};
    $set::lib_list_char = $set::lib_type{$type}{list};
    $set::skin_sheet    = $set::lib_type{$type}{skin};
  }
}

### シートアーカイブ --------------------------------------------------
sub sheetZipPath {
  my ($dir, $file) = @_;
  return "${dir}${file}.zip";
}
sub sheetLegacyDirPath {
  my ($dir, $file) = @_;
  return "${dir}${file}";
}
sub sheetFilePath {
  my ($dir, $file, $name) = @_;
  return "${dir}${file}/${name}";
}
sub sheetFileExists {
  my ($dir, $file, $name) = @_;
  my $zipPath = sheetZipPath($dir, $file);
  return 1 if zipMemberExists($zipPath, $name);
  return -f sheetFilePath($dir, $file, $name);
}
sub nextSheetZipStream {
  my ($zip) = @_;
  # 2.087未満では未読データが次のエントリに混入することがあるため、先に読み捨てる。
  # https://github.com/pmqs/IO-Compress/issues/3
  if ($IO::Uncompress::Unzip::VERSION < 2.087) {
    while (1) {
      my $count = $zip->read(my $buffer, 65536);
      return -1 if !defined $count || $count < 0;
      last if $count == 0;
    }
  }
  return $zip->nextStream();
}
# コールバックが真を返す間、次のエントリに進む。読込失敗を終端として扱わない。
sub visitSheetZip {
  my ($zipPath, $visit) = @_;
  return unless -f $zipPath;

  my $zip = IO::Uncompress::Unzip->new($zipPath, Strict => 1, Transparent => 0)
    or error('500:保存済みZIPファイルを開けませんでした。');
  while (1) {
    my $header = $zip->getHeaderInfo();
    error('500:保存済みZIPファイルのヘッダーが不正です。') unless $header && defined $header->{Name};
    last unless $visit->($zip, $header->{Name});

    my $next = nextSheetZipStream($zip);
    error('500:保存済みZIPファイルの読み込みに失敗しました。') if !defined $next || $next < 0;
    last if $next == 0;
  }
  $zip->close() or error('500:保存済みZIPファイルの読み込みを正常に終了できませんでした。');
}
sub readSheetZipContent {
  my ($zip) = @_;
  my $content = '';
  while (1) {
    my $count = $zip->read(my $buffer, 65536);
    error('500:保存済みZIPファイルの読み込みに失敗しました。') if !defined $count || $count < 0;
    last if $count == 0;
    $content .= $buffer;
  }
  return $content;
}
sub zipMemberExists {
  my ($zipPath, $member) = @_;
  my $found = 0;
  visitSheetZip($zipPath, sub {
    my ($zip, $name) = @_;
    $found = $name eq $member;
    return !$found;
  });
  return $found;
}
sub isSheetBinaryEntry {
  my $name = shift;
  return $name =~ /^image[0-9]*\.(?:png|jpe?g|gif|webp)$/i ? 1 : 0;
}
sub readZipMember {
  my ($zipPath, $member, $binary) = @_;
  $binary = isSheetBinaryEntry($member) if !defined $binary;
  my $content;
  visitSheetZip($zipPath, sub {
    my ($zip, $name) = @_;
    return 1 if $name ne $member;
    $content = readSheetZipContent($zip);
    return 0;
  });
  return undef unless defined $content;
  return $binary ? $content : decode('UTF-8', $content);
}
sub readSheetFile {
  my ($dir, $file, $name) = @_;
  my $zipPath = sheetZipPath($dir, $file);
  my $content = readZipMember($zipPath, $name, 0);
  return $content // readLegacySheetFile($dir, $file, $name, 0);
}
sub readSheetFileBinary {
  my ($dir, $file, $name) = @_;
  my $zipPath = sheetZipPath($dir, $file);
  my $content = readZipMember($zipPath, $name, 1);
  return $content // readLegacySheetFile($dir, $file, $name, 1);
}
sub readLegacySheetFile {
  my ($dir, $file, $name, $binary) = @_;
  my $path = sheetFilePath($dir, $file, $name);
  return undef if !-f $path;
  open(my $IN, '<', $path) or error "500:データファイルが開けませんでした。";
  binmode $IN if $binary;
  my $data = do { local $/; <$IN> };
  close($IN);
  return $data;
}
sub readSheetFileLines {
  my ($dir, $file, $name) = @_;
  return sheetContentLines(readSheetFile($dir, $file, $name));
}
sub sheetContentLines {
  my ($content) = @_;
  return wantarray ? () : undef if !defined $content;
  $content =~ s/\r$//mg; # CRLFのシートも各画面で同じ値として読み込む
  return split(/(?<=\n)/, $content);
}
sub readSheetRecordLines {
  my ($dir, $file, $datatype, $log, %opt) = @_;
  my @source = readSheetFileLines($dir, $file, "${datatype}.cgi");
  if(!@source){
    return () if $opt{softError};
    checkDeletedSheet();
    error('404:シートが見つかりませんでした。');
  }
  elsif($datatype ne 'logs'){
    return @source;
  }

  my @lines;
  my $hit = 0;
  foreach (@source){
    if (index($_, "=") == 0){
      if (index($_, "=${log}=") == 0){ $hit = 1; next; }
      if ($hit){ last; }
    }
    if (!$hit) { next; }
    push(@lines, $_);
  }
  if(!$hit && !$opt{softError}){ error("404:過去ログ（${log}）が見つかりません。"); }
  return @lines;
}
sub checkDeletedSheet {
  if(open (my $LIST, '<', $set::data_dir.'/deleted.cgi')){
    while(my $line = <$LIST>){
      if(index($line, "$::in{id}<") == 0){ error('410:削除されたシートです。'); }
    }
    close($LIST);
  }
  if(defined &viewNotFound) { viewNotFound(); }
}
sub sheetFileMTime {
  my ($dir, $file, $name) = @_;
  my $path = sheetFilePath($dir, $file, $name);
  return (stat($path))[9] if -f $path;
  my $zipPath = sheetZipPath($dir, $file);
  return (stat($zipPath))[9] if -f $zipPath;
  return undef;
}
sub sheetZipTmpDir {
  my $tmpDir = "${set::data_dir}/.tmp";
  if(!-d $tmpDir){
    mkdir $tmpDir or -d $tmpDir
      or error "500:ZIP一時ディレクトリの作成に失敗しました。$!";
  }
  return $tmpDir;
}
sub createSheetZipTmpFile {
  my $tmpDir = sheetZipTmpDir();
  my $tmpfile;
  my $lastError;
  foreach (1 .. 100) {
    $tmpfile = "$tmpDir/tmp_zip_$::in{mode}$::in{type}_".randomId(16);
    if(sysopen(my $TMP, $tmpfile, O_WRONLY | O_EXCL | O_CREAT)){
      close($TMP);
      return $tmpfile;
    }
    $lastError = "$!";
  }
  error "500:ZIP一時ファイルの作成に失敗しました。$lastError";
}
sub writeSheetZip {
  my ($zipPath, $entries) = @_;
  my $tmpfile;
  my @names = sort keys %{$entries};
  if(!@names){
    unlink $zipPath;
    return;
  }

  my $zipError;
  my $ok = eval {
    $tmpfile = createSheetZipTmpFile();
    my $first = shift @names;

    my $ZIP = IO::Compress::Zip->new(
      $tmpfile,
      Name   => $first,
      Method => IO::Compress::Zip::ZIP_CM_STORE(),
    ) or do { $zipError = "500:ZIPファイルの作成に失敗しました。$IO::Compress::Zip::ZipError"; die; };
    print $ZIP isSheetBinaryEntry($first) ? $entries->{$first} : encode('UTF-8', $entries->{$first});
    foreach my $name (@names){
      $ZIP->newStream(
        Name   => $name,
        Method => IO::Compress::Zip::ZIP_CM_STORE(),
      ) or do { $zipError = "500:ZIPエントリの作成に失敗しました。$IO::Compress::Zip::ZipError"; die; };
      print $ZIP isSheetBinaryEntry($name) ? $entries->{$name} : encode('UTF-8', $entries->{$name});
    }
    close($ZIP) or do { $zipError = "500:ZIPファイルの保存に失敗しました。$IO::Compress::Zip::ZipError"; die; };
    rename $tmpfile, $zipPath or do { $zipError = "500:ZIPファイルの差し替えに失敗しました。"; die; };
    1;
  };
  if(!$ok){
    my $message = $zipError || $@ || '500:ZIPファイルの保存に失敗しました。';
    unlink $tmpfile if $tmpfile && -f $tmpfile;
    error $message;
  }
}

sub readSheetZipEntries {
  my ($zipPath, $skip) = @_;
  $skip //= {};
  my %entries;
  visitSheetZip($zipPath, sub {
    my ($zip, $name) = @_;
    return 1 if $skip->{$name};
    my $content = readSheetZipContent($zip);
    $entries{$name} = isSheetBinaryEntry($name) ? $content : decode('UTF-8', $content);
    return 1;
  });
  return %entries;
}
sub cleanupSheetLegacyDir {
  my ($dir, $file, $entries, @removed) = @_;
  my $legacyDir = sheetLegacyDirPath($dir, $file);
  return if !-d $legacyDir;

  foreach my $name (keys %{$entries}, @removed){
    next if $name =~ m|/|;
    my $path = sheetFilePath($dir, $file, $name);
    unlink $path if -f $path;
  }
  rmdir $legacyDir;
}
sub updateSheetArchive {
  my ($dir, $file, $code) = @_;
  my $zipPath = sheetZipPath($dir, $file);
  my %current = readSheetZipEntries($zipPath);
  my $changed = $code->(\%current);
  if($changed){
    writeSheetZip($zipPath, \%current);
    cleanupSheetLegacyDir($dir, $file, \%current);
  }
  return $changed;
}
sub saveSheetArchive {
  my ($dir, $file, $entries) = @_;
  $entries ||= {};
  updateSheetArchive($dir, $file, sub {
    my $current = shift;
    foreach my $name (keys %{$entries}){ $current->{$name} = $entries->{$name}; }
    return 1;
  });
}
sub updateSheetFile {
  my ($dir, $file, $name, $content) = @_;
  my $zipPath = sheetZipPath($dir, $file);
  if(-f $zipPath){
    saveSheetArchive($dir, $file, { $name => $content });
  }
  else {
    sysopen(my $OUT, sheetFilePath($dir, $file, $name), O_WRONLY | O_TRUNC | O_CREAT)
      or error "500:データファイルが開けませんでした。";
    flock($OUT, 2);
    binmode $OUT if isSheetBinaryEntry($name);
    print $OUT $content;
    close($OUT);
  }
}
sub deleteSheetFile {
  my ($dir, $file, $name) = @_;
  my $zipPath = sheetZipPath($dir, $file);
  my $legacyDeleted = unlink sheetFilePath($dir, $file, $name);
  if(-f $zipPath){
    my $zipDeleted = updateSheetArchive($dir, $file, sub {
      my $current = shift;
      return 0 if !exists $current->{$name};
      delete $current->{$name};
      return 1;
    });
    return $zipDeleted || $legacyDeleted;
  }
  return $legacyDeleted;
}

### プレイヤー名取得 --------------------------------------------------
sub getPlayerName {
  my $userId = shift;
  return '' unless $userId;
  open (my $FH, '<', $set::userfile);
  while (my $line = <$FH>) {
    if(index($line, "$userId<") == 0){
      my ($id, $name, $mail) = (split /<>/, $line)[0,2,3];
      close($FH);
      return ($name,$mail);
    }
  }
  close($FH);
  return '';
}

### 過去ログに最新値を引き継ぐ項目 --------------------------------------------------
sub latestImageKeys {
  my ($pc) = @_;
  return grep { /\Aimage(?:Update|Fit|Percent|Position[XY]|Copyright(?:URL)?|Spoiler)?[0-9]*\z/ } keys %$pc;
}

sub applyLatestLogData {
  my ($log, $current, %opt) = @_;
  my @keys = (qw/protect forbidden hide/, latestImageKeys($current));
  if ($opt{keepMissingImages}) {
    # 閲覧時は当時画像がなかった枠に後から登録した画像を表示しない。
    @keys = grep { !/\Aimage[0-9]*\z/ || $log->{$_} } @keys;
  }
  delete @$log{latestImageKeys($log)};
  @$log{@keys} = @$current{@keys};
}

### 最新データ取得 --------------------------------------------------
sub readLatestSheetData {
  my ($dir, $file) = @_;
  my %pc;
  foreach my $line (readSheetRecordLines($dir, $file, 'data')){
    chomp $line;
    my ($key, $value) = split(/<>/, $line, 2);
    $pc{$key} = $value;
  }
  return %pc;
}

sub getLatestData {
  my ($dir, $file, @keys) = @_;
  my %pc = readLatestSheetData($dir, $file);
  return map { $_ => $pc{$_} } @keys;
}

### 作成時刻の取得 --------------------------------------------------
sub isSheetBirthTime {
  my ($value) = @_;
  my $now = time;
  return defined($value) && length($value) <= length($now)
    && $value =~ /\A[0-9]+\z/ && $value > 0 && $value <= $now;
}

sub resolveSheetBirthTime {
  my ($stored, $file) = @_;
  return $stored if isSheetBirthTime($stored);
  # 新規保存時のファイル名は、先頭に0を付けない作成時のUnix秒。
  return $file if isSheetBirthTime($file) && $file =~ /\A[1-9][0-9]{9,}\z/;
  return undef;
}

sub hasBirthTimeFallbackMetadata {
  my ($pc) = @_;
  return ($pc->{ver} // '') =~ /\S/ && defined(parseSheetUpdateTime($pc->{updateTime}));
}

### 暗号化 --------------------------------------------------
my $USE_ARGON2 = eval {
  require Crypt::Argon2;
  Crypt::Argon2->import(qw/argon2id_pass argon2id_verify/);
  1;
} ? 1 : 0;

my $CRYPT_METHOD;
sub getCryptMethod {
  return $CRYPT_METHOD if defined $CRYPT_METHOD;

  my $test;

  # SHA-512 crypt
  $test = crypt('a', '$6$testsalt$');
  if (defined $test && index($test, '$6$') == 0) {
    return $CRYPT_METHOD = 'sha512';
  }
  # SHA-256 crypt
  $test = crypt('a', '$5$testsalt$');
  if (defined $test && index($test, '$5$') == 0) {
    return $CRYPT_METHOD = 'sha256';
  }
  # MD5 crypt
  $test = crypt('a', '$1$testsalt$');
  if (defined $test && index($test, '$1$') == 0) {
    return $CRYPT_METHOD = 'md5';
  }

  return $CRYPT_METHOD = '';
}

sub validatePasswordHash {
  my ($hash, $prefix) = @_;
  if (!defined $hash || $hash =~ /^\*/ || ($prefix && index($hash, $prefix) != 0)) {
    error('500:パスワードの暗号化に失敗しました');
  }
  return $hash;
}

sub encrypt {
  my $plain = shift;
  return '' if !defined $plain || $plain eq '';

  if($USE_ARGON2){
    my $salt = createSalt(16);
    my $time_cost = 3;
    my $memory_cost = 65536; # 64 MiB
    my $parallelism = 1;
    my $tag_length = 32;
    return validatePasswordHash(
      argon2id_pass($plain, $salt, $time_cost, $memory_cost, $parallelism, $tag_length),
      '$argon2id$'
    );
  }

  # crypt()
  my $method = getCryptMethod();
  my $CRYPT_ROUNDS = 100000;
  if ($method eq 'sha512') {
    my $salt = createSalt(16, 1);
    return validatePasswordHash(
      crypt($plain, "\$6\$rounds=$CRYPT_ROUNDS\$$salt\$"),
      '$6$'
    );
  }
  if ($method eq 'sha256') {
    my $salt = createSalt(16, 1);
    return validatePasswordHash(
      crypt($plain, "\$5\$rounds=$CRYPT_ROUNDS\$$salt\$"),
      '$5$'
    );
  }
  if ($method eq 'md5') {
    my $salt = createSalt(8, 1);
    return validatePasswordHash(
      crypt($plain, "\$1\$$salt\$"),
      '$1$'
    );
  }

  error('500:安全なパスワード暗号化方式を利用できません');
}

sub verifyCrypt {
  my($plain,$crypt) = @_;
  return 0 if !defined $plain || !defined $crypt || $plain eq '' || $crypt eq '';

  if($USE_ARGON2 && $crypt =~ /^\$argon2id\$/){
    return argon2id_verify($crypt, $plain) ? 1 : 0;
  }
  return crypt($plain,$crypt) eq $crypt;
}

sub createSalt {
  my ($length, $cryptSafe) = @_;

  if(!$cryptSafe && open(my $RND, '<:raw', '/dev/urandom')){
    my $salt = '';
    if(read($RND, $salt, $length) == $length){
      close($RND);
      return $salt;
    }
    close($RND);
  }

  my @salts = ('0'..'9','A'..'Z','a'..'z','.','/');
  my $salt = '';
  1 while (length($salt .= $salts[rand(@salts)]) < $length);
  return $salt;
}

### 支援者キー --------------------------------------------------
sub getSupporterDate {
  my ($timestamp) = @_;
  my ($day, $month, $year) = (gmtime(($timestamp // time) + 9 * 3600))[3..5];
  return sprintf('%04d-%02d-%02d', $year + 1900, $month + 1, $day);
}

sub isSupporterDate {
  my ($date) = @_;
  return 0 unless defined $date && $date =~ /\A([1-9][0-9]{3})-([0-9]{2})-([0-9]{2})\z/;
  # 存在しない日付（平年の2月29日など）を設定した場合も無効とする。
  return defined eval { Time::Local::timegm(0, 0, 0, $3, $2 - 1, $1) };
}

sub getSupporterInfo {
  my ($supporterId, $today) = @_;
  return unless defined $supporterId && $supporterId =~ /\A[0-9A-Za-z_-]+\z/;
  my $entry = $set::supporterKeys{$supporterId};
  return unless ref($entry) eq 'HASH' && defined $entry->{key} && !ref($entry->{key}) && length $entry->{key};
  return unless isSupporterDate($entry->{start}) && isSupporterDate($entry->{end});
  $today //= getSupporterDate();
  return unless $entry->{start} le $today && $today le $entry->{end};
  return { supporterId => $supporterId, supporterUntil => $entry->{end} };
}

sub getSupporterId {
  my ($key) = @_;
  return unless defined $key && !ref($key) && length $key;
  my $today = getSupporterDate();
  my $match;
  foreach my $supporterId (keys %set::supporterKeys) {
    my $entry = $set::supporterKeys{$supporterId};
    next unless ref($entry) eq 'HASH' && ($entry->{key} // '') eq $key;
    next unless getSupporterInfo($supporterId, $today);
    return if defined $match; # 同じ配布キーで複数の資格が有効な場合は登録しない。
    $match = $supporterId;
  }
  return $match;
}

### ログイン --------------------------------------------------
sub isMasterAccount {
  my ($id) = @_;
  return $id && $set::masterid && $id eq $set::masterid && set::isSharedMasterId($id);
}

sub registrationIdRules {
  my $max = 64;
  return (
    registrationIdPattern => "(?!0\$)[0-9A-Za-z]{1,$max}",
    registrationIdMaxLength => $max,
    registrationIdHelp => "半角英数字1〜${max}文字で入力してください。「0」だけのIDは使用できません。",
  );
}

sub registrationIdError {
  my ($id) = @_;
  my %rules = registrationIdRules();
  return $rules{registrationIdHelp} unless defined $id && $id =~ /\A(?:$rules{registrationIdPattern})\z/;
  return 'そのIDは使用されています。'
    if set::isSharedMasterId($id) || any { defined $_ && $_ eq $id } ($set::masterid, @set::reserved_registration_ids);
  return '';
}

sub registrationKeyRequired {
  return length($set::registerkey // '') > 0;
}

sub registrationKeyError {
  my ($key) = @_;
  return '' unless registrationKeyRequired();

  # CGI入力と、UTF-8をデコードして読み込んだ設定をUTF-8バイト列で比較する。
  my ($submitted, $configured) = map { utf8::is_utf8($_) ? encode('UTF-8', $_) : $_ }
    ($key // '', $set::registerkey);
  return $submitted eq $configured ? '' : '登録キーが間違っています。';
}

sub passwordLoginEnabled {
  return $set::password_login if defined $set::password_login;
  return !$set::oauth_service || keys(%set::oauthProviders) > 0;
}

sub oauthProviderConfig {
  my ($provider) = @_;
  return unless $provider =~ /\A(?:Google|Discord|X)\z/;
  if (keys %set::oauthProviders) {
    my $config = $set::oauthProviders{$provider};
    return unless ref($config) eq 'HASH';
    return unless $config->{clientId} && $config->{clientSecret} && $config->{redirectUrl};
    return $config;
  }
  return unless $provider eq $set::oauth_service;
  return unless $set::oauth_client_id && $set::oauth_secret_id && $set::oauth_redirect_url;
  return {
    clientId => $set::oauth_client_id,
    clientSecret => $set::oauth_secret_id,
    redirectUrl => $set::oauth_redirect_url,
    scope => $set::oauth_scope,
    loginUrl => $set::oauth_login_url,
  };
}

sub resetEndpoint {
  my ($configured_url, $allow_http) = @_;
  return unless defined $configured_url && $configured_url =~ m{\Ahttps?://[^\x00-\x20\x7f\\]+\z}i;
  require URI;
  my $url = URI->new($configured_url);
  return unless ($allow_http || $url->scheme eq 'https')
    && $url->host && !defined $url->userinfo
    && !defined $url->query && !defined $url->fragment;
  my $authority = $url->authority // '';
  return unless $authority =~ /\A(?:\[([^\[\]]+)\]|[^:\[\]]+)(?::([0-9]+))?\z/;
  my ($ipv6, $port) = ($1, $2);
  if (defined $ipv6) {
    require Socket;
    return unless defined Socket::inet_pton(Socket::AF_INET6(), $ipv6);
  }
  return if defined $port && ($port < 1 || $port > 65535);
  return $url;
}

sub cgiPasswordResetUrl {
  my ($host, $port, $path) = @ENV{qw(SERVER_NAME SERVER_PORT SCRIPT_NAME)};
  return unless defined $host && defined $path && $path =~ m{\A/};
  $host = "[$host]" if $host =~ /:/ && $host !~ /\A\[/;
  return unless $host =~ /\A(?:[A-Za-z0-9_.-]+|\[[0-9A-Fa-f:.]+\])\z/;

  my $https = ($ENV{HTTPS} // '') =~ /\A(?:on|1)\z/i || ($port // '') eq '443';
  my $scheme = $https ? 'https' : 'http';
  my $default_port = $https ? 443 : 80;
  $port //= $default_port;
  return unless $port =~ /\A[0-9]{1,5}\z/;
  my $authority = $port == $default_port ? $host : "$host:$port";
  return resetEndpoint("$scheme://$authority$path", 1);
}

sub passwordResetUrl {
  if (length($set::password_reset_url // '')) {
    return resetEndpoint($set::password_reset_url);
  }

  my $reset_url;
  foreach my $provider (qw(Google Discord X)){
    my $config = oauthProviderConfig($provider) or next;
    my $url = resetEndpoint($config->{redirectUrl}) or return cgiPasswordResetUrl();
    my $path = $url->path;
    return cgiPasswordResetUrl() unless $path =~ s{/oauth\.cgi\z}{/index.cgi};
    $url->path($path);
    return cgiPasswordResetUrl() if defined $reset_url && $url->canonical->as_string ne $reset_url->canonical->as_string;
    $reset_url //= $url;
  }
  return $reset_url // cgiPasswordResetUrl();
}

sub oauthProviderTemplateParams {
  my ($provider) = @_;
  my $appearance = $set::oauthLoginButtons{$provider};
  $appearance = {} unless ref($appearance) eq 'HASH';
  return (
    service => $provider,
    providerLabel => $appearance->{label} || $provider,
    providerSvg => $appearance->{svg},
    providerBackgroundColor => $appearance->{backgroundColor} || '#fff',
    providerTextColor => $appearance->{textColor} || '#1f1f1f',
  );
}

sub enabledOAuthProviders {
  return grep { oauthProviderConfig($_) } qw(Google Discord X);
}

sub setLoginTemplate {
  my ($template, $forRegistration) = @_;
  my @providers = map { +{ oauthProviderTemplateParams($_), forRegistration => $forRegistration } }
    enabledOAuthProviders();
  my $passwordLogin = passwordLoginEnabled();
  $template->param(
    PASSWORD_LOGIN => $passwordLogin,
    OAUTH_PROVIDERS => \@providers,
    CAN_REGISTER => $passwordLogin || @providers > 0,
  );
}

sub accountOAuthIdentities {
  my ($source, $stored) = @_;
  my %identities;
  return \%identities unless ($source // '') eq 'Account';
  foreach my $entry (split /,/, ($stored // '')) {
    my ($provider, $subject) = $entry =~ /\A(Google|Discord|X):([0-9]{1,64})\z/;
    $identities{$provider} = $subject if defined $provider;
  }
  return \%identities;
}

sub setAccountIdentities {
  my ($row, $identities) = @_;
  $row->[1] = '' unless userHasPassword($row->[1], $row->[5]);
  $row->[5] = 'Account';
  $row->[6] = join(',', map { "$_:$identities->{$_}" } sort keys %$identities);
}

sub oauthUnlinkRemainingMethod {
  my ($provider, $identities, $password_account, $session_method) = @_;
  return unless exists $identities->{$provider} && oauthProviderConfig($provider);
  # 所属制限のあるDiscordは、現在の設置先で有効なDiscordセッションがある場合に残せる。
  return 'oauth' if any {
    $_ ne $provider && oauthProviderConfig($_) &&
      ($_ ne 'Discord' || !@set::oauth_discord_login_servers || $session_method eq 'Discord')
  } keys %$identities;
  return $password_account ? 'password' : undef;
}

sub userHasPassword {
  my ($hash, $provider) = @_;
  $provider //= '';
  return $hash && $hash ne 'DELETED'
    && ($provider eq 'Account' || $provider eq 'Password' || $provider !~ /\S/);
}

sub canResetPassword {
  my ($id, $hash, $provider) = @_;
  return 0 unless userHasPassword($hash, $provider);
  return 1 unless isUnmarkedNumericId($id, $provider);
  # 旧OAuthアカウントと区別できないため、ユーザー一覧の由来を管理者が確認した場合のみ許可する。
  return $set::legacy_numeric_ids_are_password_accounts && !$set::oauth_service && !keys(%set::oauthProviders);
}

sub isUnmarkedNumericId {
  my ($id, $provider) = @_;
  return ($provider // '') !~ /\S/ && $id =~ /\A[0-9]{1,64}\z/;
}

sub passwordResetScope {
  my ($account) = @_;
  return 'password-reset:'.sha256_hex(encode('UTF-8', join("\0", map { $_ // '' } @$account[0,1,3,7,8])));
}

sub loginAccountLine {
  my ($account) = @_;
  # 末尾の支援者識別子（9）は旧形式では空欄として扱う。
  return join('<>', map { $_ // '' } @$account[0..9])."<>\n";
}

sub getLoginAccount {
  my ($id) = @_;
  open my $READ, '<', $set::userfile or return;
  while (my $line = <$READ>) {
    next unless index($line, "$id<>") == 0;
    $line =~ s/\r?\n\z//;
    return split /<>/, $line, -1;
  }
  return;
}

sub userFilePathForWrite {
  my $path = $set::userfile;
  return $path unless -l $path;
  # リンク自体を更新せず、共有元と同じファイルとロックを使う。
  my $target = Cwd::abs_path($path);
  error('500:ユーザー一覧の参照先を確認できませんでした。')
    unless defined $target && !-l $target;
  return $target;
}

sub logIn {
  my ($id, $password) = @_;
  if(!passwordLoginEnabled()){ error('403:パスワードログインは無効です。'); }
  my ($key, $generation) = getKey($id, $password);
  error('ログインできませんでした。') unless $key;

  print startLoginSession($id, 'Password', '', $key, $generation);
  if($set::url_home){ print "Location: $set::url_home\n\n"; }
  else { print "Location: ./\n\n"; }
}

my $login_session_version = 'protected-cookie';

sub startLoginSession {
  my ($id, $method, $verified_guilds, $key, $expected_generation) = @_;
  $key //= secureRandomHex(32);
  overwriteFile($set::login_users, sub {
    my ($READ, $WRITE) = @_;
    my $account = getSessionAccount($id, $method, $verified_guilds);
    return '401:ログインに失敗しました。'
      if !$account || (defined $expected_generation && $account->{generation} ne $expected_generation);
    my $now = time;
    while (my $line = <$READ>){
      my (undef, undef, $created, undef, undef, undef, $version) = split /<>/, $line;
      next unless ($version // '') eq $login_session_version && $now - ($created // 0) < 86400 * 365;
      print $WRITE $line or return '500:ログイン情報を保存できませんでした。';
    }
    return '500:ログイン情報を読み込めませんでした。' if $READ->error;
    print $WRITE join('<>', $id, $key, $now, $method, $verified_guilds, $account->{generation},
      $login_session_version, $account->{supporterId}, "\n")
      or return '500:ログイン情報を保存できませんでした。';
    return;
  }, 0600);
  undef $::loginSessionCache;
  return setCookie($set::cookie, $id, $key, '+365d');
}

sub loginMethodEnabled {
  my ($method, $verifiedGuilds) = @_;
  return 0 unless $method;
  return passwordLoginEnabled() if $method eq 'Password';
  return 0 unless oauthProviderConfig($method);
  return 1 unless $method eq 'Discord' && @set::oauth_discord_login_servers;
  return hasAllowedDiscordGuild($verifiedGuilds);
}

# 発行時に、認証中のパスワード変更・連携解除・削除を検出する。
sub getSessionAccount {
  my ($id, $method, $verifiedGuilds) = @_;
  return undef unless loginMethodEnabled($method, $verifiedGuilds);
  my ($userId, $hash, undef, undef, undef, $source, $stored, $generation, undef, $supporterId) = getLoginAccount($id);
  return undef unless defined $userId && defined $hash && $hash ne 'DELETED';
  if ($method eq 'Password') {
    return undef unless userHasPassword($hash, $source);
  }
  else {
    return undef unless exists accountOAuthIdentities($source, $stored)->{$method};
  }
  return { generation => $generation // '', supporterId => $supporterId // '' };
}

sub hasAllowedDiscordGuild {
  my ($verified_guilds) = @_;
  my %verified = map { $_ => 1 } split /,/, ($verified_guilds // '');
  return any { exists $verified{$_} } @set::oauth_discord_login_servers;
}

my $windows_random_api;

sub secureRandomHex {
  my ($length) = @_;
  my $bytes;
  if ($^O eq 'MSWin32') {
    unless ($windows_random_api) {
      eval {
        require Win32::API;
        Win32::API->VERSION(0.84);
        1;
      } or error('500:Windowsで認証用の乱数を取得するには Win32::API 0.84 以上が必要です。');
      $windows_random_api = Win32::API::More->new('bcrypt.dll', 'BCryptGenRandom', 'NPII', 'I')
        or error('500:Windowsの認証用乱数APIを初期化できませんでした。');
    }
    $bytes = "\0" x $length;
    # BCRYPT_USE_SYSTEM_PREFERRED_RNG。既定の乱数生成器を使うためハンドルはNULL。
    my $status = $windows_random_api->Call(0, $bytes, $length, 0x02);
    error('500:認証に必要な乱数を取得できませんでした。')
      unless defined $status && $status == 0;
  }
  else {
    open my $RANDOM, '<:raw', '/dev/urandom'
      or error('500:認証に必要な乱数を取得できませんでした。');
    my $read = read($RANDOM, $bytes, $length);
    error('500:認証に必要な乱数を取得できませんでした。')
      unless defined $read && $read == $length;
    close($RANDOM);
  }
  return unpack('H*', $bytes);
}

### キー取得 --------------------------------------------------
sub getKey {
  my ($id, $password) = @_;
  my (undef, $hash, undef, undef, undef, $provider, undef, $generation) = getLoginAccount($id);
  return 0 unless userHasPassword($hash, $provider) && verifyCrypt($password, $hash);
  my $upgrade = $USE_ARGON2 && $hash !~ /^\$argon2id\$/;
  if ($upgrade || isUnmarkedNumericId($id, $provider)) {
    my $new_hash = $upgrade ? encrypt($password) : $hash;
    return 0 unless updatePasswordRecord($id, $hash, $new_hash);
  }
  my $key = secureRandomHex(32);
  return wantarray ? ($key, $generation // '') : $key;
}
sub updatePasswordRecord {
  my ($id, $old_hash, $new_hash) = @_;
  my $updated = 0;
  overwriteFile(userFilePathForWrite(), sub {
    my ($READ, $WRITE) = @_;
    while (my $line = <$READ>){
      my @data = split(/<>/, $line, -1);
      if($data[0] eq $id && userHasPassword($data[1], $data[5]) && $data[1] eq $old_hash){
        $data[1] = $new_hash;
        $data[5] = 'Password' unless ($data[5] // '') =~ /\S/;
        $data[6] //= "\n";
        print $WRITE join('<>', @data);
        $updated = 1;
      }
      else{
        print $WRITE $line;
      }
    }
  }, 0600);
  return $updated;
}

# セッション発行と競合しないよう、失効処理からユーザー一覧の保存までロックを保持する。
sub updateAccountAndRevokeSessions {
  my ($id, $update) = @_;
  withLock($set::login_users, sub {
    overwriteFile(userFilePathForWrite(), sub {
      my ($read, $write) = @_;
      my $message = $update->($read, $write);
      return $message if $message;
      return '500:ユーザー情報を更新できませんでした。' if $read->error || $write->error;

      # セッションの削除に失敗した場合は、認証情報の変更も取り消す。
      return removeLockedSessions($id);
    }, 0600);
  });
}

### アカウント削除 --------------------------------------------------
sub deleteLoginAccount {
  my ($session, $authorize) = @_;
  my $id = $session->{id};
  updateAccountAndRevokeSessions($id, sub {
    my ($READ, $WRITE) = @_;
    my $deleted;
    while (my $line = <$READ>) {
      if (index($line, "$id<>") != 0) {
        print $WRITE $line;
        next;
      }
      my @account = split /<>/, $line =~ s/\r?\n\z//r, -1;
      return '401:ログインし直してください。'
        if $deleted || $account[1] eq 'DELETED' || ($account[7] // '') ne $session->{generation};
      my $error = $authorize->(\@account);
      return $error if $error;
      print $WRITE "$id<>DELETED<><><>\n" or return '500:ユーザー情報を保存できませんでした。';
      $deleted = 1;
    }
    return $deleted ? undef : '401:アカウントを確認できませんでした。';
  });

  print setCookie($set::cookie, '', '', '-1d');
  info('アカウントの削除が完了しました');
}

### ログアウト --------------------------------------------------
sub removeLockedSessions {
  my ($id, $key) = @_;
  undef $::loginSessionCache;
  return overwriteLockedFile($set::login_users, sub {
    my ($READ, $WRITE) = @_;
    while (my $line = <$READ>) {
      my ($user_id, $session_key) = split /<>/, $line;
      next if $user_id eq $id && (!defined($key) || $session_key eq $key);
      print $WRITE $line or return '500:ファイルを保存できませんでした。';
    }
    return '500:ログイン情報を読み込めませんでした。' if $READ->error;
    return;
  }, 0600);
}

sub logOut {
  my ($id, $key) = getCookie();
  if ($id && $key) {
    withLock($set::login_users, sub {
      my $message = removeLockedSessions($id, $key);
      error($message) if $message;
    });
  }
  print setCookie($set::cookie, '', '', '-1d');

  if($set::url_home){ print "Location: $set::url_home\n\n"; }
  else { print "Location: ./\n\n"; }
}
### ログインチェック --------------------------------------------------
sub check {
  my $session = getLoginSession();
  return $session ? $session->{id} : 0;
}

sub getLoginSession {
  my ($userId, $sessionKey) = &getCookie;
  return if !$userId || !$sessionKey;
  my $cache = $::loginSessionCache;
  if (!$cache || $cache->{userId} ne $userId || $cache->{sessionKey} ne $sessionKey) {
    # 失効済みのCookieでも同じ一覧を再検索しないよう、該当なしの結果も保持する。
    $::loginSessionCache = {
      userId => $userId, sessionKey => $sessionKey,
      session => scalar readLoginSession($userId, $sessionKey),
    };
  }
  my $session = $::loginSessionCache->{session} or return;
  my $supporter = getSupporterInfo($session->{supporterId});
  return {
    %$session,
    isMaster => isMasterAccount($session->{id}) ? 1 : 0,
    isSupporter => $supporter ? 1 : 0,
    supporterUntil => $supporter ? $supporter->{supporterUntil} : '',
  };
}

sub readLoginSession {
  my ($userId, $sessionKey) = @_;
  open my $FH, '<', $set::login_users or return;
  while (my $line = <$FH>){
    next unless index($line, "$userId<>") == 0;
    $line =~ s/\r?\n\z//;
    my (undef, $key, $created, $method, $verifiedGuilds, $generation, $version, $supporterId) = split /<>/, $line, -1;
    next unless ($version // '') eq $login_session_version;
    next unless $sessionKey eq $key && $created =~ /\A[0-9]+\z/ && time - $created < 86400 * 365;
    return unless loginMethodEnabled($method, $verifiedGuilds);
    return {
      id => $userId, key => $key, created => $created, method => $method,
      generation => $generation, supporterId => $supporterId // '',
    };
  }
  return;
}

# 呼び出し側でログイン情報のロックを取得済み。再登録時は未反映の端末がある場合だけ書き換える。
sub syncLockedSupporterSessions {
  my ($current, $supporterId) = @_;
  my $id = $current->{id};
  my $now = time;
  my $failure = '500:ログイン情報に反映できませんでした。同じ支援者キーをもう一度登録してください。';
  my $updatedLine = sub {
    my ($line) = @_;
    return unless index($line, "$id<>") == 0;
    my @fields = split /<>/, $line =~ s/\r?\n\z//r, -1;
    return unless ($fields[6] // '') eq $login_session_version
      && $fields[2] =~ /\A[0-9]+\z/ && $now - $fields[2] < 86400 * 365;
    return if ($fields[7] // '') eq $supporterId;
    $fields[7] = $supporterId;
    $fields[8] //= '';
    return join('<>', @fields)."\n";
  };

  if ($current->{supporterId} eq $supporterId) {
    open my $fh, '<', $set::login_users or error($failure);
    my $pending;
    while (my $line = <$fh>) {
      if ($updatedLine->($line)) { $pending = 1; last; }
    }
    error($failure) if $fh->error;
    close $fh;
    return 0 unless $pending;
  }

  my $failed = overwriteLockedFile($set::login_users, sub {
    my ($read, $write) = @_;
    while (my $line = <$read>) {
      print $write ($updatedLine->($line) // $line) or return $failure;
    }
    return $failure if $read->error;
    return;
  }, 0600);
  error($failure) if $failed;
  undef $::loginSessionCache;
  return 1;
}

sub isRecentLogin {
  my ($session) = @_;
  my $now = time;
  return $session && $session->{method} && defined $session->{created}
    && $session->{created} <= $now
    && $now - $session->{created} < 900;
}

sub accountActionToken {
  my ($session, $purpose) = @_;
  return hmac_sha256_hex(encode('UTF-8', join("\0", $session->{id}, $purpose)), $session->{key});
}

sub requireAccountAction {
  my ($token, $purpose, $tokenError) = @_;
  my $session = getLoginSession() or error('401:ログインしてください。');
  error('403:' . ($tokenError // 'アカウント画面を開き直してから操作してください。'))
    unless ($ENV{REQUEST_METHOD} // '') eq 'POST' && defined $token
      && $token eq accountActionToken($session, $purpose);
  return $session;
}

### Cookieセット --------------------------------------------------
sub setCookie {
  my $value   = "$_[1]<>$_[2]";
  my $https = ($ENV{HTTPS} // '') =~ /\A(?:on|1)\z/i || ($ENV{SERVER_PORT} // '') eq '443';
  my $cookie = new CGI::Cookie(
    -name    => $_[0] ,
    -value   => $value ,
    -expires => $_[3] ,
    -httponly => 1,
    -secure => $https,
    -samesite => 'Lax',
  );
  return ("Set-Cookie: $cookie\n");
}

### Cookieゲット --------------------------------------------------
sub getCookie {
  my %cookies = fetch CGI::Cookie;
  my $value   = $cookies{$set::cookie}->value if(exists $cookies{$set::cookie});
  my @return = split(/<>/, $value);
  return @return;
}

### ランダムID生成 --------------------------------------------------
sub randomId {
  my @char = (0..9,'a'..'z','A'..'Z'); 
  my $s;
  1 while (length($s .= $char[rand(@char)]) < $_[0]);
  return $s;
}
# 『-』は使用可能にしないこと

### トークンチェック --------------------------------------------------
sub storeToken {
  my ($token, $expires, $scope, $payload) = @_;
  appendFile($set::tokenfile, sub {
    my ($WRITE) = @_;
    flock($WRITE, LOCK_EX) or error('500:認証情報を保存できませんでした。');
    print $WRITE join('<>', $token, $expires, $scope // '', defined $payload ? ($payload, '') : (), "\n")
      or error('500:認証情報を保存できませんでした。');
  });
}

sub checkToken {
  my $in_token = shift;
  my $scope = shift // '';
  my $flag = 0;
  open my $FH, '+<', $set::tokenfile or return 0;
  flock($FH, LOCK_EX) or error('500:認証情報を確認できませんでした。');
  my @list = <$FH>;
  seek($FH, 0, 0);
  foreach (@list){
    my ($token, $time, $storedScope) = (split/<>/, $_);
    $storedScope =~ s/\r?\n\z// if defined $storedScope;
    if   ($token eq $in_token && $time >= time && ($storedScope // '') eq $scope){ $flag = 1; }
    elsif($time < time) {  }
    else { print $FH $_; }
  }
  truncate($FH, tell($FH));
  close($FH);

  return $flag;
}
### メール送信 --------------------------------------------------
sub sendmail {
  my $from    = encode('MIME-Header', "ゆとシートⅡ")." <$set::admimail>";
  my $to      = shift;
  my $subject = encode('MIME-Header', shift);
  my $message = shift;

  $from    =~ s/\r|\n//g;
  $to      =~ s/\r|\n//g;
  $subject =~ s/\r|\n//g;

  my $null = File::Spec->devnull;
  open (my $MA, "|($set::sendmail -t) > $null") or return 0;
  local $SIG{PIPE} = 'IGNORE';
  my $written = print $MA "To: $to\n",
    "From: $from\n",
    "Subject: $subject\n",
    "Content-Transfer-Encoding: 8bit\n",
    "Content-Type: text/plain; charset=utf-8\n\n",
    $message;
  my $submitted = close($MA);
  return $written && $submitted;
}

### URIエスケープ --------------------------------------------------
sub uri_escape_utf8 {
  my($tmp) = @_;
  $tmp = encode('utf8',$tmp);
  $tmp =~ s/([^\w])/'%'.unpack("H2", $1)/ego;
  $tmp =~ tr/ /+/;
  $tmp = decode('utf8',$tmp);
  return($tmp);
}

### 端数切り上げ --------------------------------------------------
sub ceil {
  my $num = shift;
  my $val = 0;

  $val = 1 if($num > 0 and $num != int($num));
  return int($num + $val);
}

### 正の数に+追加/0なら空 --------------------------------------------------
sub addNum {
  my $num = shift;
  return ($num > 0) ? "+$num" : ($num == 0) ? '' : $num;
}

### 算術演算子の連続を最適化 --------------------------------------------------
sub optimizeOperator {
  my $text = shift;
  $text =~ s/\+\++/\+/g;
  $text =~ s/\+-/-/g;
  $text =~ s/-\+/-/g;
  return $text;
}
sub optimizeOperatorFirst {
  my $text = shift;
  $text =~ s/^\+\++/\+/;
  $text =~ s/^\+-/-/;
  $text =~ s/^-\+/-/;
  return $text;
}
### 数値3桁区切り --------------------------------------------------
sub commify {
  my $num = shift;
  $num=~s/([0-9]{1,3})(?=(?:[0-9]{3})+(?![0-9]))/$1,/g;
  return $num;
}

### 整数判定 --------------------------------------------------
sub isInteger {
  $_[0] =~ /^[+-]?[0-9]+$/;
}
sub hasInteger {
  foreach(@_) {
    return 1 if isInteger($_);
  }
  return 0;
}

### 整数の範囲制限 --------------------------------------------------
sub limitInteger {
  my ($value, $min, $max) = @_;
  return '' unless defined($value) && $value =~ /\A[+-]?[0-9]+\z/;
  return max($min, min($max, 0 + $value));
}

### 一覧用の整数 --------------------------------------------------
sub listIntegerOverflow { return 1_000_000_000; }
sub limitListInteger {
  my ($value, $min) = @_;
  # 9桁までは実値、10億以上は一つの値として記録する。
  my $max = listIntegerOverflow();
  return limitInteger($value, $min // -$max, $max);
}

### エポック秒 => 年-月-日 時:分 --------------------------------------------------
sub epocToDate {
  my ($min, $hour, $day, $mon, $year) = (localtime(shift))[1..5];
  return sprintf("%04d-%02d-%02d %02d:%02d",$year+1900,$mon+1,$day,$hour,$min);
}
sub epocToDateQuery {
  my ($sec, $min, $hour, $day, $mon, $year) = (localtime(shift))[0..5];
  return sprintf("%04d-%02d-%02d-%02d-%02d-%02d",$year+1900,$mon+1,$day,$hour,$min, $sec);
}

sub parseSheetUpdateTime {
  my ($date) = @_;
  return undef unless defined($date) && $date =~ /\A([0-9]{4})-([0-9]{2})-([0-9]{2}) ([0-9]{2}):([0-9]{2})(?::([0-9]{2}))?\z/;
  return scalar eval { timelocal($6 // 0, $5, $4, $3, $2 - 1, $1) };
}

### 数式を安全にevalする --------------------------------------------------
sub s_eval {
  my $i = shift;
  $i =~ y/ 　\t//d;
  if($i =~ /[^0-9,\+\-\*\/\%\(\) ]/){ $i = 0; }
  $i =~ s/,([0-9]{3}(?![0-9]))/$1/g;
  return eval($i);
}

### 前後の空白削除 --------------------------------------------------
sub trim {
  return shift =~ s/^\s+|\s+$//gr;
}

### 一覧用の文字列を整形 --------------------------------------------------
sub formatListGroup {
  my ($group, $groups) = @_;
  return '' unless defined($group) && length($group);
  $groups //= \@set::groups;
  return (any { escapePcData($_->[0]) eq $group } @$groups) ? $group : '';
}

sub normalizeListText {
  my ($text, $max, $callback) = @_;
  $text //= '';
  $text =~ s/[|｜]([^|｜]+?)《.+?》/$1/g;
  $text = removeTags(removeRuby(unescapeTags($text)));
  $text = $callback->($text) if $callback;
  $text = trim($text);
  return defined($max) ? truncateListText($text, $max) : $text;
}

sub formatListPageSummary {
  my ($summary, $forbidden) = @_;
  return '' if $forbidden || !defined $summary;
  my $text = unescapeTagsLines($summary);
  $text =~ s/&lt;br&gt;|<[^>]*>/ /gi;
  return escapeThanSign(normalizeListText($text, 35, sub { $_[0] =~ s/\s+/ /gr }));
}

sub normalizeListName {
  my ($name, $aka, $max) = @_;
  $name //= '';
  my $text = normalizeListText(($aka ? "“$aka”" : '').$name);
  return $text if listTextPrefix($text, $max) eq $text;

  my $baseName = $aka ? normalizeListText($name) : $text;
  if(length($baseName)){
    # 二つ名の中にある、対になった引用符も含めて読み取る。
    my $withoutAka = $baseName =~ s/\A\s*(?:(?<aka>“(?:[^“”]++|(?&aka))*”)\s*)+//r;
    $text = length($withoutAka) ? $withoutAka : $baseName;
  }
  return truncateListText($text, $max);
}

my $recordListDisplaySeparator = '␞';
my $recordListSeparator = '␟';
sub joinRecordListValues {
  return join $recordListSeparator, map { escapeThanSign(escapeSeparator($_)) } @_;
}
sub limitRecordListCount {
  my @values = deduplicate(grep { length } @_);
  splice @values, 100 if @values > 100;
  return @values;
}
sub splitRecordListValues {
  my $field = shift // '';
  return map { unescapeSeparator($_) }
    split /\Q$recordListSeparator\E/, $field, -1;
}
sub formatRecordListDisplay {
  my ($display, @values) = @_;
  return joinRecordListValues($display).$recordListDisplaySeparator.joinRecordListValues(@values);
}
sub formatRecordListNames {
  my ($displayName, $hasPageTitle, @names) = @_;
  $displayName = normalizeListName($displayName, undef, 108);
  @names = map { normalizeListName($_, undef, 108) } @names;

  # 検索用の名前と山括弧の表記をそろえてから重複を除く。
  unshift @names, escapeThanSign($displayName) unless $hasPageTitle;
  @names = limitRecordListCount(@names);

  # 先頭の名称が空欄のときも、空の表示名を検索用の名称と分ける。
  return formatRecordListDisplay($displayName, @names)
    if $hasPageTitle || ($displayName eq '' && @names);
  return joinRecordListValues(@names);
}

sub listTextPrefix {
  my ($text, $max) = @_;
  # escapePcDataで生成する文字参照は1文字分として数える。
  my ($prefix) = ($text // '') =~ /\A((?:&(?:amp|quot|lt|gt|#9246|#9247);|.){0,$max})/s;
  return $prefix;
}

sub truncateListText {
  my ($text, $max) = @_;
  my $prefix = listTextPrefix($text, $max);
  return $text if $prefix eq ($text // '');
  return $prefix.'..';
}

### 最終参加卓 --------------------------------------------------
sub getLastSession {
  my ($pc) = @_;
  # 対象の履歴がない場合は、保存済みの最終参加卓を使う。
  my $title = $pc->{lastSession};
  foreach my $i (reverse 1 .. ($pc->{historyNum} // 0)){
    if($pc->{"history${i}Gm"} && $pc->{"history${i}Title"}){
      $title = $pc->{"history${i}Title"};
      last;
    }
  }
  return normalizeListText($title, 108);
}

### 改行変換 --------------------------------------------------
sub convertEscapedBrToNewlines {
  my $pc = shift;
  for my $key (@_) {
    next unless defined $pc->{$key};
    $pc->{$key} =~ s/&lt;br&gt;/\n/g;
  }
}
sub convertNewlinesToBrTag {
  my $pc = shift;
  for my $key (@_) {
    next unless defined $pc->{$key};
    $pc->{$key} =~ s/\r\n?|\n/<br>/g;
  }
}

### エスケープ --------------------------------------------------
sub escapePcData {
  my $text = shift;
  $text =~ s/&/&amp;/g;
  $text =~ s/"/&quot;/g;
  $text =~ tr/\r\n//d;
  $text = escapeThanSign($text);
  $text = escapeSeparator($text);
  return $text;
}
sub escapeThanSign {
  my $text = shift;
  $text =~ s/</&lt;/g;
  $text =~ s/>/&gt;/g;
  return $text;
}
sub escapeSeparator {
  my $text = shift;
  $text =~ s/␞/&#9246;/g;
  $text =~ s/␟/&#9247;/g;
  return $text;
}
sub normalizeHashtags {
  my $text = shift;
  $text =~ s/\s/ /g; #空白統一
  $text =~ tr/ / /s; #空白詰める
  $text =~ tr/０-９Ａ-Ｚａ-ｚ/0-9A-Za-z/;
  $text =~ tr/＋－＊／．，＿/\+\-\*\/\.,_/;
  return $text;
}
sub formatListTags {
  my ($tags) = @_;
  my $remaining = 300 - 2; # タグ検索に使う前後の空白を含める。
  my @kept;
  foreach my $tag (split ' ', ($tags // '')){
    my $length = length($tag) + (@kept ? 1 : 0);
    next if $length > $remaining;
    push @kept, $tag;
    $remaining -= $length;
  }
  return ' '.join(' ', @kept).' ';
}

### アンスケープ --------------------------------------------------
sub unescapeSeparator {
  my $text = shift;
  $text =~ s/&#9246;/␞/g;
  $text =~ s/&#9247;/␟/g;
  return $text;
}


### タグ変換 --------------------------------------------------
sub sheetRecordSelector {
  my ($type) = @_;
  return $set::lib_type{$type}{selectRecord} if defined($type) && exists $set::lib_type{$type};
  return;
}
sub hasRecordSheets {
  return any { $_->{selectRecord} } values %set::lib_type;
}
sub sheetLinkPattern {
  my $record = hasRecordSheets() ? qr{(?:/(?<recordId>[A-Za-z0-9_-]+))?} : '';
  # 表示名の角括弧は対応する組だけを含め、タグを閉じる括弧を越えない。
  return qr{
    \[
      (?<label>(?:[^\[\]\n]|(?&brackets))+?)
      \#(?<sheetId>[A-Za-z0-9-]+)$record
    \]
    (?(DEFINE)(?<brackets>\[(?:[^\[\]\n]++|(?&brackets))*\]))
  }x;
}

sub unescapeTags {
  my ($text, %opt) = @_;
  unless($opt{linksFormatted}){
    $text =~ s/&amp;/&/g;
    $text =~ s/&quot;/"/g;
  }
  $text =~ s/&lt;br&gt;/\n/gi;

  #$text =~ s/\{\{([0-9\+\-\*\/\%\(\) ]+?)\}\}/s_eval($1);/eg;

  $text =~ s#(―{2,})#<span class="d-dash">$1</span>#g;

  $text =~ s{©}{<i class="s-icon copyright">©</i>}gi;

  if($set::game eq 'sw2'){
    if($::in{mode} ne 'download'){
      $text =~ s/\[魔\]/<img alt="&#91;魔&#93;" class="i-icon" src="${set::icon_dir}item_magic.png">/gi;
      $text =~ s/\[刃\]/<img alt="&#91;刃&#93;" class="i-icon" src="${set::icon_dir}item_edge.png">/gi;
      $text =~ s/\[打\]/<img alt="&#91;打&#93;" class="i-icon" src="${set::icon_dir}item_blow.png">/gi;
      $text =~ s/\[流\]/<img alt="&#91;流&#93;" class="i-icon" src="${set::icon_dir}item_school.png">/gi;
      $text =~ s/\[ア\]/<img alt="&#91;ア&#93;" class="i-icon" src="${set::icon_dir}item_school_a.png">/gi;
      $text =~ s/\[テ\]/<img alt="&#91;テ&#93;" class="i-icon" src="${set::icon_dir}item_school_t.png">/gi;
      $text =~ s/\[特\]/<img alt="&#91;特&#93;" class="i-icon" src="${set::icon_dir}item_local.png">/gi;
    }
    else {
      $text =~ s|\[魔\]|<img alt="&#91;魔&#93;" class="i-icon" src="data:image/webp;base64,UklGRngAAABXRUJQVlA4TGwAAAAvDUADEJUwqm2rSmh72cEmtnAOl7eMwJ+7zogw28hpOPMa4UHcl0zaNkgVlL67ppBtBAjj/MUO5DeYtE2KbLc8HtGup3ve0ssIJGMUH2QWX6zWQv8NUmOoKtlKw84kPYHu3EhQYAK96yf1aB0=">|gi;
      $text =~ s|\[刃\]|<img alt="&#91;刃&#93;" class="i-icon" src="data:image/webp;base64,UklGRnQAAABXRUJQVlA4TGcAAAAvDUADEA5HbSMJEtB9L43lcuiOSHdjqKqoJMJsI6D9JjGQMz0yBW3bMPwB92+SggYEGKestBqxCXiAz6/MF3vqbz4X8f/vInwp2NqETVZh0yRFBVsZBdjKXDDNXIBmFkgb0ESL1FwBAA==">|gi;
      $text =~ s|\[打\]|<img alt="&#91;打&#93;" class="i-icon" src="data:image/webp;base64,UklGRngAAABXRUJQVlA4TGsAAAAvDUADEA4HbSNJEqj78BymA3eA+sFQUpdSitq2gfgj7PktgQGYyKRtSq8qmsmZJpC0Ya1We/3OmYAHpP2ufrcRz/n/f3cZPkXKpUt3aQQNKQ6UoxGwCfVICXGA2FaI7US2BfEsDi045A3yFgA=">|gi;
      $text =~ s|\[流\]|<img alt="&#91;流&#93;" class="i-icon" src="data:image/webp;base64,UklGRqAAAABXRUJQVlA4TJQAAAAvDUADENVACeBIkIQPnpc389pe3lvZVREN4UUahyRcQds2TNt9BMM0/nwmRW3bQD35kxyIvSqlbRswrPf2+aKpMGkDpjO3fL6w/d3nz52A88P3nRn4zf0F9ydcSaSQs+k/cGnb1vho0i1KONjStVsAomhS1wBp2nfJKk1r4NCeUHHO1GXdFvuKmqTq2T6AQM72Gx4E">|gi;
      $text =~ s|\[ア\]|<img alt="&#91;ア&#93;" class="i-icon" src="data:image/webp;base64,UklGRmgAAABXRUJQVlA4TFwAAAAvDUADEFUwattI0O8ILKkDeviOxOwuhrRR07YBm6r6TzCdAIJsG6n5k23/BKzhfa+rn3z70xNUAziDwgM/Rw2QxDpMIrRxR9vChSEerMmJNqfQcgElXhI8rsHrAg==">|gi;
      $text =~ s|\[テ\]|<img alt="&#91;テ&#93;" class="i-icon" src="data:image/webp;base64,UklGRmQAAABXRUJQVlA4TFcAAAAvDUADEFUwiCTJiZH/BwSiDG+YuGRhA5G2zfz7u5LSA7IBylRhpiBtA0ZU/RvbnYDHeHe1qc/+3zctkV7x1GTQoCsRzYFCBBgzD9ASADYAsTJp5tZjqE0A">|gi;
      $text =~ s|\[特\]|<img alt="&#91;特&#93;" class="i-icon" src="data:image/webp;base64,UklGRogAAABXRUJQVlA4THwAAAAvDUADECdAJm3jX1Rl1EjZOSFk2Uj+BKd0Dufw669k2Uj+Aud0CAfx+49k0jZ1Vf9/LY1F21WA/XcVGESyU+elUwEJgwA4ogAFbab+TX08RPR/AhbvzUOS0EZ5UjZMniVNAe6SijkiHJrCnJKbObTr6Bf0ccZH2c3vIik2">|gi;
    }
    if($::SW2_0){
      $text =~ s/(\[[常主補宣条選]\])+/&textToIcon($&);/egi;
      $text =~ s/「((?:[○◯〇＞▶〆☆≫»□☐☑🗨▽▼]|&gt;&gt;)+)/"「".&textToIcon($1);/egi;
    } else {
      $text =~ s/(\[[常準主補宣]\])+/&textToIcon($&);/egi;
      $text =~ s/「((?:[○◯〇△＞▶〆☆≫»□☐☑🗨]|&gt;&gt;)+)/"「".&textToIcon($1);/egi;
    }
    $text =~ s|\[[⤴↑]\]|<i class="s-icon uplift">⤴</i>|g;
    $text =~ s|\[[⤵↓]\]|<i class="s-icon calm">⤵</i>|g;
    $text =~ s|\[♡\]|<i class="s-icon heart">♡</i>|g;
  }


  # パレットでは改行を保持し、ルビやリンク以外の装飾は複数行でも除去する。
  my $decoration = $opt{palette} ? qr/.+?/s : qr/.+?/;
  our @linkPlaceholders;
  unless($opt{linksFormatted}){
    $text =~ s/((?:making|能力値作成(?:履歴)?)#([0-9]+(?:-[0-9]+)?))/ &generateLinkTag("?&mode=making&num=$2",$1) /egi if($set::game eq 'sw2'); # メイキングリンク
    my $urlChar = $opt{palette} ? qr/[^"\n]/ : qr/[^"]/;
    $text =~ s/\[\[(.+?)&gt;((?:(?!<br>)$urlChar)+?)\]\]/ &generateLinkTag($2,$1) /egi; # リンク
    my $sheetLink = sheetLinkPattern();
    $text =~ s/$sheetLink/
      generateLinkTag(
        "?id=$+{sheetId}" . (defined($+{recordId}) ? "&amp;record=$+{recordId}" : ''),
        $+{label},
      )
    /eg; # シート内リンク
    $text =~ s/(https?:\/\/[^\s\<]+)/ &generateLinkTag($1,$1) /egi; # 自動リンク
  }

  $text =~ s/'''($decoration)'''/<span class="oblique">$1<\/span>/gi; # 斜体
  $text =~ s/''($decoration)''/<b>$1<\/b>/gi;  # 太字
  $text =~ s/%%($decoration)%%/<span class="strike">$1<\/span>/gi;  # 打ち消し線
  $text =~ s/__($decoration)__/<span class="underline">$1<\/span>/gi;  # 下線
  $text =~ s/\{\{($decoration)\}\}/<span class="transparent">$1<\/span>/gi;  # 透明
  $text =~ s/[|｜]([^|｜\n]+?)《(.+?)》/<ruby><rp>｜<\/rp>$1<rp>《<\/rp><rt>$2<\/rt><rp>》<\/rp><\/ruby>/gi; # なろう式ルビ
  $text =~ s/《《($decoration)》》/<span class="text-em">$1<\/span>/gi; # カクヨム式傍点

  $text =~ s/\x{FFFC}(\d+)\x{FFFC}/$linkPlaceholders[$1-1]/g unless $opt{linksFormatted}; # リンク後処理

  $text =~ s/\n/<br>/g unless $opt{palette};

  if($set::game eq 'sw2'){
  }

  return $text;

  sub generateLinkTag {
    my $url = shift;
    my $txt = shift;
    $txt =~ s{<a .+?>|</a>}{}g; # 内側のリンクは削除（二重リンク防止）
    push @linkPlaceholders, $url;
    my $number = "\x{FFFC}" . scalar(@linkPlaceholders) . "\x{FFFC}";
    if($txt =~ "^https?://"){ $txt = $number; } # $txtがURL形式なら$urlと同じに（二重リンクとURLの偽り防止）
    if($url =~ /^[#\.\/\?]/){ return '<a href="'.$number.'">'.$txt.'</a>'; }
    else { return '<a href="'.$number.'" target="_blank">'.$txt.'</a>'; }
  }
}
sub unescapeTagsLines {
  my $text = shift;
  $text =~ s/&lt;br&gt;/\n/gi;

  $text =~ s|^//(.*?)\n?$||gm; # コメントアウト

  $text =~ s/\\\\\n/<br>/gi;

  $text =~ s/^LEFT:/<\/p><p class="left">/gim;
  $text =~ s/^CENTER:/<\/p><p class="center">/gim;
  $text =~ s/^RIGHT:/<\/p><p class="right">/gim;

  my $d_count = 0;
  $d_count += ($text =~ s/^\[(&gt;|[vＶｖ])\]\*\*\*\*(.*?)$/"<\/p><details @{[$1 eq '&gt;' ? '' : 'open']}><summary class=\"header4\">$2<\/summary><div class=\"detail-body\"><p>"/gime);
  $d_count += ($text =~ s/^\[(&gt;|[vＶｖ])\]\*\*\*(.*?)$/"<\/p><details @{[$1 eq '&gt;' ? '' : 'open']}><summary class=\"header3\">$2<\/summary><div class=\"detail-body\"><p>"/gime);
  $d_count += ($text =~ s/^\[(&gt;|[vＶｖ])\]\*\*(.*?)$/"<\/p><details @{[$1 eq '&gt;' ? '' : 'open']}><summary class=\"header2\">$2<\/summary><div class=\"detail-body\"><p>"/gime);
  $d_count += ($text =~ s/^\[(&gt;|[vＶｖ])\]\*(.*?)$/"<\/p><details @{[$1 eq '&gt;' ? '' : 'open']}><summary class=\"header1\">$2<\/summary><div class=\"detail-bod\"><p>"/gime);
  $d_count += ($text =~ s/^\[(&gt;|[vＶｖ])\](.+?)$/"<\/p><details @{[$1 eq '&gt;' ? '' : 'open']}><summary>$2<\/summary><div class=\"detail-body\"><p>"/gime);
  $d_count += ($text =~ s/^\[(&gt;|[vＶｖ])\]$/"<\/p><details @{[$1 eq '&gt;' ? '' : 'open']}><summary>詳細<\/summary><div class=\"detail-body\"><p>"/gime);
  while($text =~ s/^\[-{3,}\]\n?$/<\/p><\/div><\/details><p>/im) {
    $d_count--;
    last if $d_count <= 0;
  }

  $text =~ s/^-{4,}$/<\/p><hr><p>/gim;
  $text =~ s/^( \*){4,}$/<\/p><hr class="dotted"><p>/gim;
  $text =~ s/^( \-){4,}$/<\/p><hr class="dashed"><p>/gim;
  $text =~ s/^\*\*\*\*(.*?)$/<\/p><h5>$1<\/h5><p>/gim;
  $text =~ s/^\*\*\*(.*?)$/<\/p><h4>$1<\/h4><p>/gim;
  $text =~ s/^\*\*(.*?)$/<\/p><h3>$1<\/h3><p>/gim;
  $text =~ s/^\*(.*?)$/<\/p><h2>$1<\/h2><p>/gim;

  $text =~ s/(?:^(?:\|(?:.*?))+\|[hc]?(?:\n|$))+/'<\/p>'.&generateTable($&).'<p>'/egim;

  $text =~ s/^\:(.*?)\|(.*?)$/<dt>$1<\/dt><dd>$2<\/dd>/gim;
  $text =~ s/(<\/dd>)\n/$1/gi;
  $text =~ s/<\/dd><dt>\s*<\/dt><dd>/&lt;br&gt;/gi;
  $text =~ s/(?!<\/dd>)(<dt>.*?<\/dd>)(?!<dt>)/<\/p><dl class="note-description">$1<\/dl><p>/gi;
  $text =~ s/<dt> *?<\/dt>//gim;

  $text =~ s/\n<\/p>/<\/p>/gi;
  $text =~ s/(^|<p(?:.*?)>|<hr(?:.*?)>)\n/$1/gi;
  $text =~ s/<p><\/p>//gi;
  $text =~ s/\n/&lt;br&gt;/gi;

  while($d_count > 0) {
    $text .= "</div></details>";
    $d_count--;
  }

  return $text;
}

sub generateTable {
  my $text = shift;
  my $output = '<table class="note-table">';
  my @data;
  my @classes;
  foreach my $line (split("\n", $text)){
    $line =~ s/^\|//;
    if   (!@data && $line eq 'data-table|'){ $output = '<table class="data-table">'; next; }
    elsif(!@data && $line eq 'max-table|' ){ $output = '<table class="note-table width-max">'; next; }
    elsif($line =~ /c$/){ (my $row, @classes) = generateTableCol($line); $output .= $row; next; }
    elsif($line =~ /h$/){ $output .= generateTableHeader($line); next; }
    my @row = split('\|', $line);
    push(@data, [ @row ]);
  }
  my $row_num = 0;
  foreach my $row (@data){
    $output .= "<tr>";
    my $col_num = 0;
    my $colspan = 1;
    foreach my $col (@{$row}){
      my $rowspan = 1;
      my $td = 'td';
      while($data[$row_num+$rowspan][$col_num] eq '~'){ $rowspan++; }
      $col_num++;
      my @classesCell;
      if($classes[$col_num-1]){ push(@classesCell, @{$classes[$col_num-1]}); }
      if   ($col eq '&gt;'){ $colspan++; next; }
      elsif($col eq '~')   { next; }
      elsif($col =~ s/^~//){ $td = 'th' }
      else {
        while($col =~ s/^(LEFT|CENTER|RIGHT|NOWRAP|SMALL)://){
          push(@classesCell, lc($1));
        }
        foreach my $class (reverse @classesCell){
          if($class =~ /^(left|center|right)$/){
            @classesCell = grep { $_ eq $class || !/^(left|center|right)$/ } @classesCell;
            last;
          }
        }
      }
      $output .= "<$td";
      if($colspan > 1){ $output .= ' colspan="'.$colspan.'"'; $colspan = 1; }
      if($rowspan > 1){ $output .= ' rowspan="'.$rowspan.'"'; }
      if(@classesCell){ $output .= ' class="'.join(' ',@classesCell).'"' }
      $output .= ">$col</$td>";
    }
    $output .= "</tr>";
    $row_num++;
  }
  $output .= "</table>";

  return $output;

  sub generateTableCol {
    my @out;
    my @col = (split(/\|/, $_[0]));
    pop @col;
    my @classes;
    foreach(@col){
      if($_ eq '&gt;'){
        push @out, '>';
        push @classes, '>';
      }
      else {
        my ($style, @class) = &generateTableStyle($_);
        push @out, $style;
        push @classes, \@class;
      }
    }
    foreach (0 .. $#out){
      my $n = 1;
      while ($out[$_] eq '>'){
        $out[$_] = $out[$_+$n];
        $n++
      }
      my $n = 1;
      while ($classes[$_] eq '>'){
        $classes[$_] = $classes[$_+$n];
        $n++
      }
    }
    return '<colgroup>'.(join '', @out).'</colgroup>', @classes;
  }
  sub generateTableStyle {
    my $text = shift;
    my $style;
    my @class;
    while($text =~ s/^(LEFT|CENTER|RIGHT|NOWRAP|SMALL)://){
      push @class, lc($1);
    }
    if($text =~ /^([0-9]+)(px|em|\%)/){
      my $num = $1; my $type = $2;
      if   ($type eq 'px' && $num > 300){ $num = 300 }
      elsif($type eq 'em' && $num >  20){ $num =  20 }
      elsif($type eq  '%' && $num > 100){ $num = 100 }
      $style .= "width:calc(${num}${type} + 1em + 1px);";
    }
    return "<col style=\"$style\">", @class,
  }
  sub generateTableHeader {
    my $line = shift;
    my $output;
    $line =~ s/h$//;
    $output .= "<thead><tr>";
    my $colspan = 1;
    foreach my $col (split('\|', $line)){
      my $td = 'td';
      if   ($col eq '&gt;'){ $colspan++; next; }
      elsif($col =~ s/^~//){ $td = 'th' }
      $output .= "<$td";
      if($colspan > 1){ $output .= ' colspan="'.$colspan.'"'; }
      $output .= ">$col</$td>";
    }
    $output .= "</tr></thead>";
    return $output;
  }
}
### タグ削除 --------------------------------------------------
sub removeTags {
  my $text = $_[0];
  $text =~ s#<rp>[\|｜]</rp>##g;
  $text =~ s#<rp>[《]</rp>#(#g;
  $text =~ s#<rp>[》]</rp>#)#g;
  $text =~ s/<img alt="&#91;(.)&#93;"/[$1]<img /g;
  $text =~ s/<.+?>//g;
  $text =~ s/&#91;/[/g;
  $text =~ s/&#93;/]/g;
  return $text;
}
sub removeRuby {
  my $text = shift;
  $text =~ s#<rt>.*?</rt>|<rp>.*?</rp>##g;
  return $text;
}

sub normalizePaletteVariableName {
  my ($text, $linksFormatted) = @_;
  return trim(removeTags(removeRuby(unescapeTags($text // '', linksFormatted => $linksFormatted))));
}

### 性別 --------------------------------------------------
sub checkGender {
  my $gender = shift // '';
  my $m_flag; my $f_flag; my $n_flag;
  $gender =~ s/^(.+?)[\(（].*?[）\)]$/$1/;
  $gender =~ tr/Ａ-Ｚａ-ｚ/A-Za-z/;
  if($gender =~ /男|おとこ|オトコ|♂|雄|オス|爺|漢|(?<!fe)m(ale|$)|(?<!wo)man/i) { $m_flag = 1 }
  if($gender =~ /女|おんな|オンナ|♀|雌|メス|婆|娘|f(em(ale)?|$)|woman/i) { $f_flag = 1 }
  if($gender =~ /無|なし|^[\-ー‐‑–—―−ｰ]$|non/i) { $n_flag = 1 }
  if($gender =~ /両|半|トランス|ノンバ|non-?b|cross|Ft[MX]|Mt[FX]|^[XA]/i) { $m_flag = 1; $f_flag = 1 }

  return
    ($m_flag && $f_flag) ? 'cross' :
    ($n_flag) ? 'none' :
    ($m_flag) ? 'male' :
    ($f_flag) ? 'female' :
    'unknown'
}

### RGB>HSL --------------------------------------------------
sub rgbToHsl {
  my $re = shift || 0;
  my $gr = shift || 0;
  my $bl = shift || 0;
  my $RGB_MAX = 255;
  my $HUE_MAX = 360;
  my $SATURATION_MAX = 100;
  my $LIGHTNESS_MAX = 100;

  my $max = max($re,$gr,$bl);
  my $min = min($re,$gr,$bl);
  my ($hu, $sa, $li);

  # Hue
  my $hp = $HUE_MAX / 6;
  if   ($max == $min) { $hu = 0; }
  elsif ($re == $max) { $hu = $hp * (($gr - $bl) / ($max - $min)); }
  elsif ($gr == $max) { $hu = $hp * (($bl - $re) / ($max - $min)) + $HUE_MAX / 3; }
  else                { $hu = $hp * (($re - $gr) / ($max - $min)) + $HUE_MAX * 2 / 3; }
  if ($hu < 0) { $hu += $HUE_MAX; }

  # Saturation
  my $cnt = ($max + $min) / 2;
  if ($max == $min) { $sa = 0; }
  elsif ($cnt < $RGB_MAX / 2) {
    if ($max + $min <= 0) { $sa = 0; }
    else { $sa = ($max - $min) / ($max + $min) * $SATURATION_MAX; }
  }
  else {
    $sa = ($max - $min) / ($RGB_MAX * 2 - $max - $min) * $SATURATION_MAX;
  }

  # Lightness
  my $li = ($max + $min) / $RGB_MAX / 2 * $LIGHTNESS_MAX;

  return ($hu, $sa, $li);
};

### デフォルトカラー --------------------------------------------------
sub setDefaultColors {
  my ($pc,$type) = @_;
  $pc->{$type.'colorHeadBgH'} //= 225;
  $pc->{$type.'colorHeadBgS'} //=   9;
  $pc->{$type.'colorHeadBgL'} //=  65;
  $pc->{$type.'colorBaseBgH'} //= 235;
  $pc->{$type.'colorBaseBgS'} //=   0;
}

### 進数変換 --------------------------------------------------
sub convert10to36 {
  my $number = shift;
  if(!$number){ return 0;}
  my @work;
  while ($number > 0) {
    unshift @work, substr("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ", $number % 36, 1);
    $number = int($number / 36);
  }
  return join('', @work);
}
### ケース変換 --------------------------------------------------
sub kebabToCamel {
  return $_[0] =~ s/-([a-z])/\u$1/gr;
}
sub snakeToCamel {
  return $_[0] =~ s/_([a-z])/\u$1/gr;
}

### 行の有無チェック --------------------------------------------------
## 数値の0も偽とする（NameとNoteは空のみ偽）
sub existsRow {
  my $prefix = shift;
  foreach(@_){
    if($_ eq 'Name' || $_ eq 'Note'){
      if($::pc{$prefix.$_} ne ''){ return 1; }
    }
    else {
      if($::pc{$prefix.$_}){ return 1; }
    }
  }
  return 0;
}
## 厳密に空/未定義のみ偽
sub existsRowStrict {
  my $prefix = shift;
  foreach(@_){
    if($::pc{$prefix.$_} ne ''){ return 1; }
  }
  return 0;
}
## 全てが真の場合のみ
sub existsRowFull {
  my $prefix = shift;
  foreach(@_){
    if(!$::pc{$prefix.$_}){ return 0; }
  }
  return 1;
}

### 配列の重複削除 --------------------------------------------------
sub deduplicate {
  my %seen;
  return grep { !$seen{$_}++ } @_;
}

### 外部データ取得 --------------------------------------------------
sub fetchText {
  require LWP::UserAgent;

  my $url = shift;
  my %OPT = @_;
  my $ua  = LWP::UserAgent->new;
  my $res = $ua->get($url);
  if ($res->is_success) {
    return $res->decoded_content;
  }

  my $message = '入力されたURLへのアクセスに失敗しました。URLに誤りがあるか、URL先に問題が発生しています。(STATUS CODE:'.$res->code.')';
  if($OPT{softError}){ return (undef, $message); }
  else               { error  '400:'.$message; }
}
sub fetchJson {
  my $url = shift;
  my %OPT = @_;
  my ($text, $message) = fetchText($url, %OPT);

  $text = utf8::is_utf8($text) ? encode('utf8', (join '', $text)) : $text;

  my $data = eval { decode_json($text) };
  unless($data) {
    $message //= 'JSONデータが取得できませんでした。URLに誤りがあるか、URL先に問題が発生しています。';
    if($OPT{softError}){ return (_error => $message); }
    else               { error  '400:'.$message; }
  }

  return %{ $data };
}

### シートURL --------------------------------------------------
sub splitSheetURL {
  my ($url) = @_;
  my ($source, $fragment) = split /#/, $url, 2;
  my ($base, $query) = split /\?/, $source, 2;
  return ($base, CGI->new($query // ''), $fragment);
}

sub sheetURLWithRecord {
  my ($url, $linkId) = @_;
  my ($base, $params, $fragment) = splitSheetURL($url);
  if(defined $linkId){ $params->param(record => $linkId); }
  else               { $params->delete('record'); }
  local $CGI::USE_PARAM_SEMICOLONS = 0;
  my $query = $params->query_string;
  return $base.($query ne '' ? '?'.$query : '').(defined $fragment ? '#'.$fragment : '');
}

### シートデータインポート --------------------------------------------------
sub importSheetData {
  my $setUrl = shift;
  my %OPT = @_;
  my $softError = $OPT{softError};

  my $returnError = sub {
    my $message = shift;
    if($softError){
      $message =~ s/^[0-9]{3}://;
      return (_error => $message);
    }
    error $message;
  };
  my $fetchJson = sub {
    my $url = shift;
    if($softError){
      my %result = fetchJson($url, softError => 1);
      return $returnError->("400:$result{_error}") if $result{_error};
      return %result;
    }
    return fetchJson($url);
  };

  ## キャラクター保管所
  if($setUrl =~ m"(^https?://charasheet\.vampire-blood\.net/m?[a-f0-9]+)"){
    if(defined &convertHokanjoToYtsheet){
      my %in = $fetchJson->($1.'.js');
      return %in if $in{_error};
      return convertHokanjoToYtsheet(\%in);
    }
    else {
      return $returnError->("400:このゲームではキャラクター保管所からのコンバートに対応していません。");
    }
  }
  ## キャラクターシート倉庫
  my $soukoPath = $OPT{soukoPath} ? quotemeta($OPT{soukoPath}) : '[^/]+';
  if($setUrl =~ m"^https?://character-sheets\.appspot\.com/${soukoPath}/edit.html"){
    if(defined &convertSoukoToYtsheet){
      $setUrl =~ s/edit\.html\?/display\?ajax=1&/;
      my %in = $fetchJson->($setUrl);
      return %in if $in{_error};
      $in{'image_url'} = $setUrl =~ s/display\?ajax=1&/image?/r;
      return convertSoukoToYtsheet(\%in);
    }
    else {
      return $returnError->("400:このゲームではキャラクターシート倉庫からのコンバートに対応していません。");
    }
  }
  ## 旧ゆとシート
  {
    foreach my $url (keys %set::convert_url){
      if($setUrl =~ s"^${url}data/(.*?).html"$1"){
        open my $IN, '<', "$set::convert_url{$url}data/${setUrl}.cgi" or return $returnError->('500:旧ゆとシートのデータが開けませんでした。');
        my %pc;
        $_ =~ s/^(.+?)<>(.*)\n$/$pc{$1} = $2;/egi while <$IN>;
        close($IN);

        return convert1to2(\%pc);
      }
    }
  }
  ## ゆとシートⅡ
  my $self = CGI->new()->url;
  $setUrl =~ s/#.*\z//;
  my ($base, $params) = splitSheetURL($setUrl);
  my $id = $params->param('id');
  if(!$id && $params->param('url')){
    return $returnError->('400:コンバートビューのURLです。元のシートURLを入力してください。');
  }

  ## 同じゆとシートⅡ
  my $hasRecordSheets = hasRecordSheets();
  my $recordLinkId = $hasRecordSheets ? $params->param('record') : undef;
  my $log = $params->param('log');
  my $sameInstall = ($base =~ s{/index\.cgi\z}{/}r) eq ($self =~ s{/index\.cgi\z}{/}r);
  my $hasLocalId = $sameInstall && defined($id) && $id ne '';
  my $localByUrl = $base eq $self || ($OPT{useLog} && $log) || defined($recordLinkId);
  my ($file, $type, $author) = $hasLocalId && ($localByUrl || $hasRecordSheets)
    ? findSheet($id) : ();
  my $selectRecord = sheetRecordSelector($type);
  if($hasLocalId && ($localByUrl || $selectRecord)){
    unless($file){
      return $returnError->('404:コンバート元のゆとシートⅡのデータが見つかりませんでした。URLに誤りがあるか、データが削除されている可能性があります。');
    }
    my $dataDir = $OPT{dataDir} || $type ? $set::lib_type{$type}{dataDir} : $set::char_dir;
    my @lines = readSheetFileLines($dataDir, $file, 'data.cgi');
    unless(@lines){
      return $returnError->('500:コンバート元のゆとシートⅡのデータが開けませんでした。');
    }
    my $parseData = sub {
      return map {
        chomp;
        my ($key, $value) = split /<>/, $_, 2;
        ($key, $value);
      } @_;
    };
    my %pc = $parseData->(@lines);

    unless($OPT{skipPermission}){
      my $LOGIN_ID = check;
      unless(
        (!$pc{forbidden}) ||
        ($pc{protect} eq 'none') ||
        ($author && ($author eq $LOGIN_ID || isMasterAccount($LOGIN_ID)))
      ){
        return $returnError->('403:閲覧・編集に制限がかかっており、コンバートできないデータです。');
      }
    }
    my $sheetURL = $self.'?id='.CGI::escape($id);
    $log ||= $params->param('backup') if ($type eq 'a' || $type eq 'd') && defined $recordLinkId;
    if($log && ($OPT{useLog} || $selectRecord)){
      my @logLines = readSheetRecordLines($dataDir, $file, 'logs', $log, softError => 1);
      return $returnError->('404:指定された過去ログが見つかりませんでした。') unless @logLines;

      my %snapshot = $parseData->(@logLines);
      applyLatestLogData(\%snapshot, \%pc);
      %pc = %snapshot;
      $sheetURL .= '&log='.CGI::escape($log);
    }
    if($selectRecord && defined $recordLinkId){
      my ($record, $message) = $selectRecord->(\%pc, $recordLinkId);
      return $returnError->($message) unless $record;
      %pc = %$record;
      $sheetURL = sheetURLWithRecord($sheetURL, $recordLinkId);
    }
    $pc{sheetURL} = $sheetURL;
    foreach my $imageNo (imageSlotNumbers(\%pc)){
      my $suffix = imageSuffix($imageNo);
      next unless $pc{"image$suffix"};
      $pc{"imageURL$suffix"} = ($OPT{imageUrlBase} || $self).qq|?id=$id&mode=image&imageNo=$imageNo&cache=$pc{"imageUpdate$suffix"}|;
      if($OPT{includeImage}){
        my $imgName = qq|image$suffix.$pc{"image$suffix"}|;
        my $imagePath = qq|${dataDir}${file}/$imgName|;
        $pc{"imagePath$suffix"} = $imagePath if -f $imagePath;
        if($::in{mode} eq 'download'){
          $pc{"imageData$suffix"} = readSheetFileBinary($dataDir, $file, $imgName);
        }
      }
    }
    $pc{convertSource} = '同じゆとシートⅡ';
    ${ $OPT{authorRef} } = $author if $OPT{authorRef};
    ${ $OPT{isLocalRef} } = 1 if $OPT{isLocalRef};
    return %pc;
  }
  ## 別のゆとシートⅡ
  {
    my %pc = $fetchJson->($setUrl.'&mode=json');
    return %pc if $pc{_error};
    $_ = escapeThanSign($_) foreach values %pc;
    if($pc{result} eq 'OK'){
      our $base_url = $setUrl;
      $base_url =~ s|/[^/]+?$|/|;
      $pc{convertSource} = '別のゆとシートⅡ';
      return %pc;
    }
    elsif($pc{result}) {
      return $returnError->("400:コンバート元のゆとシートⅡでエラーがありました。<br>> $pc{result}:$pc{message}");
    }
    elsif($pc{_error}) {
      return %pc;
    }
  }

  return $returnError->('400:有効なデータが取得できませんでした。');
}

### .htaccess作成 --------------------------------------------------
sub ensureHtaccessDenied {
  my ($dir) = @_;

  my $path = "$dir/.htaccess";
  my $content = "Require all denied\n";

  if (-e $path) {
    open(my $FH, '<', $path) or error "500:Cannot read $path: $!";

    local $/;
    my $current = <$FH>;

    close($FH);

    return 1 if $current =~ /^\s*Require\s+all\s+denied\s*$/m;

    error "500:$path already exists, but does not contain 'Require all denied'";
  }

  sysopen(my $FH, $path, O_WRONLY | O_CREAT | O_EXCL, 0644) or error "500:Cannot create $path: $!";
  print $FH $content;
  close($FH);

  return 1;
}

### テキスト整形ルール --------------------------------------------------
sub renderTextRule {
  my $type = $::pc{type} // $::in{type} // '';
  return <<~"HTML";
    <p>以下の書式で記入することで、テキスト装飾・整形が行なえます。</p>
    <section>
      <dl><dt>太字  <dd><code>''テキスト''</code>：<b>テキスト</b></dl>
      <dl><dt>斜体  <dd><code>'''テキスト'''</code>：<span class="oblique">テキスト</span></dl>
      <dl><dt>打消線<dd><code>%%テキスト%%</code>：<span class="strike">テキスト</span></dl>
      <dl><dt>下線  <dd><code>__テキスト__</code>：<span class="underline">テキスト</span></dl>
      <dl><dt>ルビ  <dd><code>|テキスト《てきすと》</code>：<ruby>テキスト<rt>てきすと</rt></ruby></dl>
      <dl><dt>傍点  <dd><code>《《テキスト》》</code>：<span class="text-em">テキスト</span></dl>
      <dl><dt>透明  <dd><code>{{テキスト}}</code>：<span class="transparent">テキスト</span>（ドラッグ反転で見える）</dl>
      <dl><dt>リンク<dd><code>[[テキスト>URL]]</code></dl>
      <dl><dt>他のシートへのリンク<dd><code>[テキスト#シートのID]</code></dl>
      @{[ defined(&renderAddTextRule) ? &renderAddTextRule() : '' ]}
    </section>
    <hr>
    <section class="multiline-rule">
      <p>
        ※以下は一部の複数行の欄でのみ有効です。
        @{[ $::multilineTargets{$type} ? "<br>（有効な欄：$::multilineTargets{$type}）<br>" : '' ]}
      </p>
      <dl><dt>大見出し<dd>行頭に<code>*</code>：1行目に記述すると項目の見出しを差し替え</dl>
      <dl><dt>中見出し<dd>行頭に<code>**</code></dl>
      <dl><dt>小見出し<dd>行頭に<code>***</code></dl>
      <dl><dt>左寄せ  <dd>行頭に<code>LEFT:</code>：以降のテキストがすべて左寄せになります。</dl>
      <dl><dt>中央寄せ<dd>行頭に<code>CENTER:</code>：以降のテキストがすべて中央寄せになります。</dl>
      <dl><dt>右寄せ  <dd>行頭に<code>RIGHT:</code>：以降のテキストがすべて右寄せになります。</dl>
      <dl><dt>横罫線（直線）<dd><code>----</code>（4つ以上のハイフン）</dl>
      <dl><dt>横罫線（点線）<dd><code> * * * *</code>（4つ以上の「スペース＋アスタリスク」）</dl>
      <dl><dt>横罫線（破線）<dd><code> - - - -</code>（4つ以上の「スペース＋ハイフン」）</dl>
      <dl><dt>表組み<dd>
        <code>|テキスト|テキスト|</code>：表組み（テーブル）を作成します。<br>
        <code>|~テキスト|</code>のようにセル頭に<code>~</code>で見出しセルになります。<br>
        <code>|&gt;|テキスト|</code>のように<code>&gt;</code>単独で右のセルと結合します。<br>
        <code>|CENTER: テキスト|</code>のようにセル頭に<code>CENTER:</code>で中央揃えになります。<br>
        <code>|RIGHT: テキスト|</code>のようにセル頭に<code>RIGHT:</code>で右揃えになります。<br>
        <code>|NOWRAP: テキスト|</code>のようにセル頭に<code>NOWRAP:</code>でそのセル内で改行しなくなります<br>
        <code>|CENTER:5em|RIGHT:10em|c</code>のように行末に<code>c</code>をつけると書式指定行となり、その列の文字揃えや幅をまとめて指定できます。<br>
        ※書式指定行では、通常の文字列は無効になります。<br>
        ※指定できる幅の単位は、<code>em</code>（1em=全角1文字）および<code>%</code>が有効です。<br>
        ※指定できる幅の上限は、それぞれ<code>20em</code>と<code>100%</code>です。<br>
      </dl>
      <dl><dt>定義リスト<dd>
        <code>:項目名|説明文</code><br>
        <code>:&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;|説明文2行目</code> 項目名を記入しないか、半角スペースで埋めると上と結合します。
      </dl>
      <dl><dt>折り畳み<dd>
        行頭に<code>[>]項目名</code>：以降のテキストがすべて折り畳みになります。<br>
        項目名を省略すると、自動的に「詳細」になります。<br>
        <code>&gt;</code>の代わりに<code>V</code><code>v</code><code>Ｖ</code><code>ｖ</code>のいずれかの文字をもちいると、デフォルトで展開状態となります（例： <code>[v]項目名</code>）。
      </dl>
      <dl><dt>折り畳み終了<dd>
        行頭に<code>[---]</code>：（ハイフンは3つ以上任意）<br>
        省略すると、以後のテキストが全て折りたたまれます。
      </dl>
      <dl><dt>コメントアウト<dd>行頭に<code>//</code>：記述した行を非表示にします。</dl>
    </section>
  HTML
}

### HTMLテンプレート出力 --------------------------------------------------
# 入力値やシートの同名項目に左右されないよう、スキンの出力直前に設定する。
sub outputSkinTemplate {
  my ($tmpl) = @_;
  my $session = getLoginSession() || {};
  $tmpl->param(
    isMaster => $session->{isMaster} // 0,
    isSupporter => $session->{isSupporter} // 0,
    supporterEnabled => %set::supporterKeys ? 1 : 0,
    supporterUntil => $session->{supporterUntil} // '',
  );
  return outputTemplate($tmpl);
}

sub outputTemplate {
  my ($tmpl) = @_;

  my $out = $tmpl->output;
  if (
    eval { $tmpl->isa('HTML::Template::Pro') }
    && !Encode::is_utf8($out)
  ) {
    $out = Encode::decode('UTF-8', $out);
  }
  return $out;
}
### アップデート・コンバート --------------------------------------------------
## バックアップ形式変更
sub checkLogFile {
  my $dir = shift;
  my $mode = shift;
  if (-d "${dir}/backup") { logFileUpdate($dir,$mode); }
}
sub logFileUpdate {
  my $dir = shift;
  my $mode = shift;

  my $lately_term    = 60*60*24;
  my $interval_long  = 60 * ($set::log_interval_long  || 60);
  my $interval_short = 60 * ($set::log_interval_short || 15);

  require Time::Local;

  my %log_name;
  open (my $IN, "${dir}/buname.cgi");
  while (<$IN>){
    chomp;
    my ($date, $name) = split('<>', $_, 2);
    if($name){ $log_name{$date} = $name; }
  }
  close($IN);

  opendir(my $DIR,"${dir}/backup");
  my @log_list;
  while (my $date = readdir($DIR)){
    if ($date =~ s/.cgi$//){
      my ($year, $month, $day, $hour, $min) = split(/-/, $date);
      my $epoc = Time::Local::timelocal(0, $min, $hour, $day, $month-1, $year-1900);
      push(@log_list, { date => $date, epoc => $epoc });
    }
  }
  closedir($DIR);

  my @tmp = map { $_->{date} } @log_list;
  @log_list = @log_list[sort {$tmp[$a] cmp $tmp[$b]} 0 .. $#tmp];

  my $latest_epoc = (stat("${dir}/data.cgi"))[9];

  my $logs_content = '';
  my $log_list_content = '';
  my $before_saved = 0;
  foreach my $i (0 .. $#log_list){
    my $date = $log_list[$i]{date};
    my $epoc = $log_list[$i]{epoc};
    my $next = $log_list[$i+1]{epoc} || $latest_epoc;
    if (
      $latest_epoc - $epoc <= $lately_term ||
      $log_name{$date} ne '' ||
      $next - $epoc >= $interval_long ||
      ($next - $epoc >= $interval_short &&
       $epoc - $before_saved >= $interval_long)
    ){
      $before_saved = $epoc;
      $logs_content .= "=${date}=\n";
      $log_list_content .= "${date}<>$epoc<>$log_name{$date}\n";
      open(my $IN,"${dir}/backup/${date}.cgi") or die;
      while (my $line = <$IN>){ $logs_content .= $line; };
      close($IN);
    }
    unlink("${dir}/backup/${date}.cgi");
  }
  $log_list_content .= "latest<>$latest_epoc<>\n";
  if($dir =~ m|^(.*/)([^/]+)$|){
    my ($sheetDir, $sheetFile) = ($1, $2);
    my %archive = (
      'data.cgi'     => readSheetFile($sheetDir, $sheetFile, 'data.cgi') // '',
      'logs.cgi'     => $logs_content,
      'log-list.cgi' => $log_list_content,
    );
    foreach my $ext (qw(png jpg jpeg gif webp)){
      my $image = readSheetFileBinary($sheetDir, $sheetFile, "image.$ext");
      $archive{"image.$ext"} = $image if defined $image;
    }
    saveSheetArchive($sheetDir, $sheetFile, \%archive);
  }
  rmdir("${dir}/backup");
  unlink("${dir}/buname.cgi");
  if($mode eq 'view'){ print "Location:./?id=$::in{id}\n\n"; }
}

### 画像設定 --------------------------------------------------
# 編集画面での変換要否と、保存時の拡張子の判定に共用する。
sub imageUploadExtensions {
  return {
    'image/gif'   => 'gif',
    'image/jpeg'  => 'jpg',
    'image/pjpeg' => 'jpg',
    'image/png'   => 'png',
    'image/x-png' => 'png',
    'image/webp'  => 'webp',
  };
}

# 支援者向け設定では通常の上限を引き下げない。
sub supporterImageLimit {
  my ($normal, $supporter) = @_;
  return $normal unless defined $supporter && $supporter =~ /\A[1-9][0-9]*\z/;
  return max($normal, $supporter);
}

# 編集・保存時のログイン状態から、1枚あたりのバイト数とアップロード可能な枠数を決める。
sub getImageUploadLimits {
  my ($sheetType) = @_;
  my $session = getLoginSession();
  my $size = $set::image_maxsize || 1024 * 1024;
  my $count = max(1, $set::image_maxcount);
  if ($session && $session->{isSupporter}) {
    $size = supporterImageLimit($size, $set::supporterImageMaxSize);
    $count = getImageSlotCount();
  }

  # 聖印・地図・エンブレムは従来の容量比率で1枠のみ。
  return (int($size / 4), 1) if $sheetType eq 'arts';
  return (int($size / 2), 1) if $sheetType eq 'country' || $sheetType eq 'clan';
  return ($size, $count);
}

sub formatImageMaxSize {
  my ($size) = @_;
  return $size >= 1048576 ? sprintf("%.3g", $size / 1048576).'MB' : sprintf("%.3g", $size / 1024).'KB';
}

# 保存済み画像の処理範囲は閲覧者のログイン状態に依存しない。
sub getImageSlotCount {
  return supporterImageLimit(max(1, $set::image_maxcount), $set::supporterImageMaxCount);
}

# 上限を引き下げた後も、画像またはセリフがある枠だけを重複なく追加する。
sub imageSlotNumbers {
  my ($pc, $count) = @_;
  $count //= getImageSlotCount();
  my %extra;
  foreach my $key (keys %$pc) {
    next unless $key =~ /\A(?:image|words)([1-9][0-9]*)\z/ && $1 > $count;
    $extra{$1} = 0 + $1 if defined $pc->{$key} && $pc->{$key} ne '';
  }
  return (1 .. $count, sort { $a <=> $b } values %extra);
}

# ファイルを差し替えずに非表示やセリフだけを変更した場合も検知する。
sub imageRevision {
  my ($pc) = @_;
  my @keys = grep {
    defined $pc->{$_} && $pc->{$_} ne ''
      && /\A(?:mainImage|image(?:Update|Fit|Percent|Position[XY]|Copyright(?:URL)?|Spoiler|Hide)?[0-9]*|words[XY]?[0-9]*)\z/
  } keys %$pc;
  return sha256_hex(encode('UTF-8', join("\0", map { $_, $pc->{$_} } sort @keys)));
}

# 画像未登録時だけ、セリフ用に選択した枠を維持する。全画像非表示時は対象外。
sub mainImageSlot {
  my ($pc, @slots) = @_;
  return visibleMainImage($pc, @slots) if any { $pc->{'image'.imageSuffix($_)} } @slots;

  my $selected = $pc->{mainImage} || 1;
  return undef unless any { $_ eq $selected } @slots;
  return $pc->{'imageHide'.imageSuffix($selected)} ? undef : $selected;
}

# 指定された画像が使えないときは、表示可能な最初の画像を選ぶ。
sub visibleMainImage {
  my ($pc, @slots) = @_;
  my $first;
  foreach my $n (@slots) {
    my $suffix = imageSuffix($n);
    next if !$pc->{"image$suffix"} || $pc->{"imageHide$suffix"};
    return $n if $n eq ($pc->{mainImage} // '');
    $first //= $n;
  }
  return $first;
}

sub imageWordKeys {
  my ($pc) = @_;
  return grep { /\Awords[0-9]*\z/ } keys %$pc;
}

sub imageSuffix {
  my $imageNo = shift;
  return $imageNo == 1 ? '' : $imageNo;
}

my @imageSpoilerTypes = (
  ['R-18',      'R-18（性的な）画像としてスポイラー'],
  ['R-18G',     'R-18G（グロテスクな）画像としてスポイラー'],
  ['sensitive', 'センシティブ（その他の理由／R-18ではない）としてスポイラー'],
  ['spoiler',   'ネタバレとしてスポイラー'],
);
sub imageSpoilerOptions {
  return map { join('=>', @$_) } @imageSpoilerTypes;
}

sub setUpdatatLineImage {
  my ($pc) = @_;
  my @data;
  foreach my $n (imageSlotNumbers($pc)){
    my $suffix = imageSuffix($n);
    next unless $pc->{"image$suffix"} && !$pc->{"imageHide$suffix"};
    my $spoiler = $pc->{"imageSpoiler$suffix"} // '';
    push @data, $n . ((any { $_->[0] eq $spoiler } @imageSpoilerTypes) ? "+$spoiler" : '');
  }
  return join(',', @data);
}

1;
