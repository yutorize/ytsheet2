################### データ削除 ###################
use strict;
#use warnings;
use utf8;
use open ":utf8";
use File::Basename qw/dirname/;

my $LOGIN_ID = check;
my $mode = $::in{mode};
my $message;


if(!$::in{id}){ error('IDがありません。'); }
if(!$::in{check1} || !$::in{check2} || !$::in{check3}){ error('確認のチェックが入っていません。'); }

my ($file, $type, $user) = authSheet($::in{id},$::in{pass},$LOGIN_ID);
changeFileByType($type);
my $dataDir = $set::char_dir;
if(!$file){ error('404:データが見つかりません。'); }
my $sheetBaseDir = $user ? "${dataDir}_${user}/" : "${dataDir}anonymous/";
my $fileDir = $user ? "_${user}/${file}" : "anonymous/${file}";

# 台帳や旧形式の画像を削除する前に、ZIPを最後まで読み取れることを確認する。
visitSheetZip(sheetZipPath($sheetBaseDir, $file), sub { return 1; });

sub deleteSheetImages {
  my ($dir, $file) = @_;
  # 設定の変更や画像情報の欠落があっても、実際に保存された画像をすべて削除する。
  my %deleted;
  my $legacyDir = sheetLegacyDirPath($dir, $file);
  if (opendir my $dh, $legacyDir) {
    foreach my $name (grep { isSheetBinaryEntry($_) } readdir $dh) {
      $deleted{$name} = 1 if unlink sheetFilePath($dir, $file, $name);
    }
    closedir $dh;
  }
  updateSheetArchive($dir, $file, sub {
    my ($entries) = @_;
    my @images = grep { isSheetBinaryEntry($_) } keys %$entries;
    delete @$entries{@images};
    $deleted{$_} = 1 foreach @images;
    return scalar @images;
  });
  return scalar keys %deleted;
}

## キャラシ削除
if($mode eq 'delete'){
  # 一覧ファイル
  overwriteFile($set::listfile, sub {
    my ($READ, $WRITE) = @_;

    foreach (<$READ>){
      if(index($_, "$::in{id}<") == 0){ $message .= '一覧から削除しました。<br>'; }
      else { print $WRITE $_; }
    }
  });

  # パスワードファイル
  overwriteFile($set::passfile, sub {
    my ($READ, $WRITE) = @_;

    foreach (<$READ>){
      if(index($_, "$::in{id}<") == 0){ $message .= 'IDを削除しました。<br>'; }
      else { print $WRITE $_; }
    }
  });

  # 個別ファイル
  if (my $deletedImages = deleteSheetImages($sheetBaseDir, $file)) {
    $message .= "画像を${deletedImages}件削除しました。<br>";
  }

  if($set::del_back){
    if (unlink "${dataDir}${fileDir}.zip")         { $message .= 'シートアーカイブを削除しました。<br>'; }
    if (unlink "${dataDir}${fileDir}/data.cgi")    { $message .= '最新データを削除しました。<br>'; }
    if (unlink "${dataDir}${fileDir}/logs.cgi")    { $message .= '過去ログデータを削除しました。<br>'; }
    if (unlink "${dataDir}${fileDir}/log-list.cgi"){ $message .= '過去ログ一覧を削除しました。<br>'; }
  }
  elsif(-f "${dataDir}${fileDir}.zip") {
    if (!-d "${dataDir}deleted"){ mkdir "${dataDir}deleted" or error("500:削除データのバックアップディレクトリの作成に失敗しました。"); }
    if(rename("${dataDir}${fileDir}.zip", "${dataDir}deleted/${user}_${file}.zip")){
      $message .= 'シートアーカイブを削除バックアップへ移動しました。<br>';
    }
  }
  
  if(rmdir "${dataDir}${fileDir}"){
    $message .= $set::del_back
      ? 'ディレクトリを削除しました。<br>シートを完全に削除しました。<br>'
      : 'ディレクトリを削除しました。<br>シートを削除しました。<br>';
  }
  else {
    if (!-d "${dataDir}deleted"){ mkdir "${dataDir}deleted" or error("500:削除データのバックアップディレクトリの作成に失敗しました。"); }
    if(rename("${dataDir}${fileDir}", "${dataDir}deleted/${user}_${file}")){
       $message .= 'シートを削除しました。<br>';
    }
  }

  if(sysopen my $FH, $set::data_dir.'/deleted.cgi', O_WRONLY | O_APPEND | O_CREAT){
    if($user){ print $FH "$::in{id}<>$file<>".time."<>$user<>\n"; }
    else { print $FH "$::in{id}<>$file<>".time."<><>\n"; }
    close ($FH);
  }
  
  info('キャラクターシートの削除',$message);
}
## 画像削除
elsif($mode eq 'img-delete'){
  my $deletedImages = deleteSheetImages($sheetBaseDir, $file);
  if($deletedImages){
    $message .= "キャラクター画像を${deletedImages}件削除しました。<br>";
  }

  # 画像差し替え
  if($set::beheaded && $deletedImages){
    foreach my $ext (qw(png jpg jpeg gif webp)){
      if(open(my $BEHEADED, '<', "${set::beheaded}.$ext")){
        binmode $BEHEADED;
        my $image = do { local $/; <$BEHEADED> };
        close($BEHEADED);
        updateSheetFile($sheetBaseDir, $file, "image.$ext", $image);
        $message .= '差し替え画像を設定しました。<br>';
        last;
      }
    }
  }
  $message .= '<a href="./?id='.$::in{id}.'">キャラクターシートを確認</a>';

  sysopen (my $FH, $::core_dir.'/data/image-delete.cgi', O_WRONLY | O_APPEND | O_CREAT) or $message .= 'デリートリストが開けませんでした。';
    if($user){ print $FH "$::in{id}<>$user<>$file<>image<>".time."<>\n"; }
    else { print $FH "$::in{id}<>-----<>$file<>image<>".time."<>\n"; }
  close ($FH);
  
  info('画像の削除',$message);
}

1;
