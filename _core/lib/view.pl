################## データ表示 ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";
use JSON::PP;
use HTML::Template;

our $LOGIN_ID = check;

our $file;
my $type;
my $author;
my $recordLinkId;
my $importedRecordLinkId;
our %convData = ();

$::in{log} ||= $::in{backup};

if($::in{id}){
  ($file, $type, $author) = findSheet($::in{id});
  if($file && defined($::in{record}) && !sheetRecordSelector($type)){
    error('404:指定されたシートに個別データはありません。');
  }
}
elsif($::in{url}){
  eval { require $set::lib_convert; };
  %convData = importSheetData($::in{url}, authorRef => \$author);
  error('403:内容が全て秘匿されているため、コンバートビューで表示できません。')
    if ($convData{forbidden} // '') eq 'all';
  $type = $convData{type};
}

changeFileByType($type);


### 各システム別処理 --------------------------------------------------
require $set::lib_view_char;

### ベース処理 --------------------------------------------------
our $selectedLogName;
sub setupViewBase {
  my (%ARGS) = @_;

  my %pc = loadSheetData();
  my $SHEET = setupViewTemplate(
    generateType      => $ARGS{generateType},
    sheetCssDir       => $ARGS{sheetCssDir},
    defaultPieceImage => $ARGS{defaultPieceImage},
  );
  ## データアップデート
  if($pc{ver} && $ARGS{updateSub} && ref $ARGS{updateSub} eq 'CODE'){
    %pc = $ARGS{updateSub}->(\%pc);
  }
  ## データマスク
  if($pc{forbidden} && !$pc{yourAuthor}){
    my @keepKeys = ('playerName','author','protect','forbidden','convertSource');
    push(@keepKeys, @{ $ARGS{maskSkipKeys} }) if $ARGS{maskSkipKeys};
    my %keep;
    $keep{$_} = $pc{$_} foreach(@keepKeys);
    if($keep{forbidden} eq 'all'){ %pc = (); }
    maskPcData(\%pc, $keep{forbidden});
    $pc{$_} = $keep{$_} foreach(@keepKeys);
    $pc{forbiddenMode} = 1;
  }
  ## 名前処理
  if(my $callback = $ARGS{nameSub}){
    $callback->(\%pc);
  }
  elsif($ARGS{nameKeys}){
    foreach my $key (@{ $ARGS{nameKeys} }){
      if(defined $pc{$key} && $pc{$key} ne ''){
        $pc{encodedNameLetter} .= $pc{$key}.$pc{"${key}Ruby"};
        $pc{titleName} = $pc{$key} if !$pc{titleName};
      }
    }
  }
  else {
    $pc{titleName} = $pc{characterName} || ($pc{aka} ? qq|“$pc{aka}”| : '');
    $pc{encodedNameLetter} = "$pc{characterName}$pc{characterNameRuby}";
    $pc{encodedNameLetter} .= qq|“$pc{aka}$pc{akaRuby}”| if $pc{aka};
  }
  # ゆとシ内リンクタグ用
  my $linkLabel = CGI::unescapeHTML($pc{titleName} // '');
  $SHEET->param(rawName => CGI::escapeHTML(escapeSheetLinkBrackets($linkLabel)));
  # タイトルバー
  if($pc{forbidden} eq 'all' && $pc{forbiddenMode}){
    $SHEET->param(titleName => '非公開データ');
  }
  else {
    $SHEET->param(titleName =>
      (removeTags removeRuby unescapeTags $pc{titleName})
      . ($::in{log} ? " 【". ($selectedLogName || $pc{updateTime}) ."】" : '')
    );
  }
  delete $pc{titleName};
  # フォント変更対象文字列
  {
    my $letters = removeTags unescapeTags $pc{encodedNameLetter};
    my %seen;
    $letters =~ s/(.)/$seen{$1}++ ? '' : $1/ge; #重複文字削除
    $SHEET->param(encodedNameLetter => uri_escape_utf8 $letters);
  }
  delete $pc{encodedNameLetter};

  ## タグ置換前にやっておきたいその他の処理
  if(my $callback = $ARGS{beforeUnescape}){
    $callback->(\%pc, $SHEET, \%ARGS);
  }
  ## タグ置換
  if($pc{ver}){
    normalizeViewTags(\%pc,
      skipKeys      => $ARGS{unescapeSkipKeys},
      skipRe        => $ARGS{unescapeSkipRe},
      multilineKeys => $ARGS{unescapeLinesKeys},
      multilineRe   => $ARGS{unescapeLinesRe},
      keepHeadings  => $ARGS{keepHeadings},
      forbiddenMode => $ARGS{forbiddenNoise},
    );
  }
  elsif(my $conv = $ARGS{convertViewMap}){ #ゆとシ以外からのコンバート
    foreach my $key (@{$conv}){
      my $in = $key.'View';
      $pc{$key} = $pc{$in} if defined $pc{$in} && $pc{$in} ne '';
    }
  }

  ## シートカラー
  setColors(\%pc, '');
  ## フォント
  setFont(\%pc, '');

  ## %pc => $SHEET
  while (my ($key, $value) = each(%pc)){
    $SHEET->param($key => $value);
  }

  ## ID / URL
  $SHEET->param(id => $::in{id});
  if($::in{url}){
    $SHEET->param(convertMode => 1);
    $SHEET->param(convertUrl => $::in{url});
  }
  ## タグ
  {
    my @tags;
    push(@tags, { URL => uri_escape_utf8($_), TEXT => $_ }) foreach(split(/ /, $pc{tags}));
    $SHEET->param(Tags => \@tags);
  }
  ## 名前出力
  unless($pc{forbidden} eq 'all' && $pc{forbiddenMode}){
    foreach my $key (@{ $ARGS{nameKeys} || [qw/characterName aka/] }){
      $SHEET->param($key => renderCharacterName( $pc{$key},$pc{"${key}Ruby"} ));
    }
  }
  ## プレイヤー名 
  if($set::playerlist && $set::id_type){
    my $plId = (split(/-/, $::in{id}))[0];
    $SHEET->param(playerName => qq|<a href="$set::playerlist?id=$plId">$pc{playerName}</a>|);
  }
  ## グループ
  # 空の専用グループ設定は、共通グループを引き継がない。
  my $groups = exists $ARGS{groups} ? $ARGS{groups} : \@set::groups;
  if($::in{url} || !@$groups){
    $SHEET->param(group => '', groupName => '');
  }
  else {
    if(!$pc{group}) {
      $pc{group} = $set::group_default;
      $SHEET->param(group => $set::group_default);
    }
    foreach (@$groups){
      if($pc{group} eq @$_[0]){
        $SHEET->param(groupName => @$_[2]);
        last;
      }
    }
  }
  ## セリフ
  if($pc{words}){
    my ($words, $x, $y) = renderWords($pc{words},$pc{wordsX},$pc{wordsY});
    $SHEET->param(words => $words);
    $SHEET->param(wordsX => $x);
    $SHEET->param(wordsY => $y);
  }

  ## バックアップ
  if($::in{id}){
    ($selectedLogName, my $list) = getLogList($set::char_dir, $main::file);
    if($ARGS{logListSub} && !$pc{forbiddenMode} && !$pc{modeDownload}){
      $ARGS{logListSub}->($list, $set::char_dir, $main::file);
    }
    $SHEET->param(LogList => $list);
    $SHEET->param(selectedLogName => $selectedLogName);
    if($pc{yourAuthor} || $pc{protect} eq 'password'){
      $SHEET->param(viewLogNaming => 1);
    }
  }
  ## robots
  if($pc{hide} || $main::login_error || ($::in{log} && !$selectedLogName)){
    $SHEET->param(noindex => 1);
  }
  
  ## パートナーの名前
  foreach my $num (1 .. $ARGS{partnerMax}){
    next unless $pc{"partner${num}Name"};
    $SHEET->param("partner${num}Name" => renderCharacterName( $pc{"partner${num}Name"},$pc{"partner${num}NameRuby"} ));
    $SHEET->param("p${num}_encodedNameLetter" => uri_escape_utf8 removeTags $pc{"partner${num}Name"}.$pc{"partner${num}NameRuby"});
  }

  return \%pc, $SHEET;
}
sub normalizeViewTags {
  my ($pc, %OPT) = @_;
  my %skip      = map { $_ => 1 } @{ $OPT{skipKeys}      // [] };
  my %multiline = map { $_ => 1 } @{ $OPT{multilineKeys} // [] };
  $skip{tags} = 1; # タグは置換しない

  foreach my $key (keys %{$pc}) {
    next if $skip{$key};
    next if ($OPT{skipRe} && $key =~ $OPT{skipRe});
    next if $key =~ /URL$/i; # URLは置換しない
    next if $key =~ /^image/; # 画像関連は置換しない
    next if $key =~ /^(?:p[0-9]+)?_error$/; # エラーメッセージは置換しない

    if($multiline{$key} || ($OPT{multilineRe} && $key =~ $OPT{multilineRe})){
      $pc->{$key} = unescapeTagsLines($pc->{$key});
      $pc->{$key} =~ s{^(?:</p>)?<h2>(.*?)</h2>}{$pc->{"head_$key"} = $1; ''}e unless $OPT{keepHeadings};
    }
    $pc->{$key} = unescapeTags($pc->{$key});

    if($OPT{forbiddenMode} && $pc->{forbiddenMode}){
      $pc->{$key} = noiseTextTag $pc->{$key};
    }
  }
}
### シートの閲覧URL --------------------------------------------------
sub selectViewRecord {
  my ($pc, $records, $selectRecord) = @_;
  # 全体が非公開の場合は、リンクIDの有効・無効を表示しない。
  return if $pc->{forbiddenMode} && $pc->{forbidden} eq 'all';

  if(!$::in{id} && $::in{url} && defined($pc->{$records->orderKey()}) && $records->count($pc) == 1){
    # 取り込み元URLですでに選ばれたレコードは、選択済みとして扱う。
    my (undef, $params) = splitSheetURL($::in{url});
    my $linkId = $params->param('record');
    my ($savedLinkId) = $records->order($pc);
    $importedRecordLinkId = $linkId if defined($linkId) && defined($savedLinkId) && $savedLinkId eq $linkId;
  }

  my $linkId = $::in{record};
  return $importedRecordLinkId unless defined $linkId;
  my ($record, $message) = $selectRecord->($pc, $linkId);
  error($message) if !$record;
  %$pc = %$record;
  return $linkId;
}

sub sheetViewURL {
  my (%OPT) = @_;
  my $sourceURL = $::in{url};
  $sourceURL = sheetURLWithRecord($sourceURL, undef) if defined($importedRecordLinkId) && !$OPT{includeRecord};
  my $query = $::in{id} ? 'id='.CGI::escape($::in{id}) : 'url='.CGI::escape($sourceURL);
  $query .= '&log='.CGI::escape($::in{log}) if $::in{log};
  $query .= '&record='.CGI::escape($recordLinkId) if $OPT{includeRecord} && defined($recordLinkId) && !defined($importedRecordLinkId);
  $query .= '&checkView=1' if ($OPT{checkView} // $::in{checkView});
  return '?'.$query;
}
sub escapeSheetLinkBrackets {
  my ($label) = @_;
  if($set::game eq 'sw2'){
    # unescapeTags がアイコンに変換する記法は、名前の角括弧と区別する。
    my $versionMarks = $::SW2_0 ? '条選' : '準';
    return $label =~ s{(\[[魔刃打流アテ特常主補宣${versionMarks}⤴↑⤵↓♡]\])|([\[\]])}{$1 // ('&#'.ord($2).';')}ger;
  }
  return $label =~ s/([\[\]])/'&#'.ord($1).';'/ger;
}
sub recordSheetLinkLabel {
  my ($name) = @_;
  # 描画されたアイコンを先に分け、文字参照で入力された角括弧と区別する。
  my $icon = qr{
    <img\s+alt="&\#91;.&\#93;"\s+class="i-icon"\s+src="[^"]*">
    | <i\s+class="s-icon\s+[^"]+"><span\s+class="raw">&\#91;.&\#93;</span></i>
    | <i\s+class="s-icon\s+(?:uplift|calm|heart)">[⤴⤵♡]</i>
  }x;
  my @parts = split /($icon)/, removeRuby($name // ''), -1;
  my $label = '';
  for my $index (0 .. $#parts){
    my $text = removeTags($parts[$index]);
    if($index % 2){
      $label .= $text =~ /\A[⤴⤵♡]\z/ ? "[$text]" : $text;
    }
    else {
      $text = CGI::unescapeHTML($text);
      $text =~ s/([&\[\]])/'&#'.ord($1).';'/ge;
      $label .= $text;
    }
  }
  return $label =~ /\S/ ? $label : '無題';
}
sub setRecordViewParams {
  my ($sheet, $linkId, $name) = @_;
  return unless defined $linkId;

  $recordLinkId = $linkId;
  return unless $::in{id};

  my $label = recordSheetLinkLabel($name);
  if($::in{log}){
    # 過去ログのURLにはログIDも含める。
    $label =~ s/>/&#62;/g;
    my $url = sheetViewURL(includeRecord => 1, checkView => 0);
    $sheet->param(recordLinkTag => "[[$label>$url]]");
  }
  else {
    $sheet->param(recordLinkTag => "[$label#$::in{id}/$linkId]");
  }
}
sub setRecordLogLinks {
  my ($links, $dir, $file, $records, $linkId, $category) = @_;
  return unless defined $linkId;

  my $hasLinkId = sub {
    my %snapshot;
    foreach my $line (split /\n/, ($_[0] // '')){
      my ($key, $value) = split /<>/, $line, 2;
      $snapshot{$key} = $value if defined $value;
    }
    return 0 if defined($category) && ($snapshot{category} // '') ne $category;
    return any { $_ eq $linkId } $records->order(\%snapshot);
  };
  my $query = "&record=$linkId";
  my %otherLinks;
  foreach my $link (@$links){
    if($link->{SELECTED}){ $link->{URL} .= $query; }
    else { $otherLinks{$link->{LOG_ID}} = $link; }
  }
  if(my $latest = delete $otherLinks{latest}){
    $latest->{URL} = $query if $hasLinkId->(readSheetFile($dir, $file, 'data.cgi'));
  }
  return unless %otherLinks;

  # ログを一度だけ読み、同じIDがある履歴では個別リンクを維持する。
  my (undef, @logs) = split /^=([^=\n]+)=[^\n]*\n/m, (readSheetFile($dir, $file, 'logs.cgi') // '');
  while(@logs){
    my $logId = shift @logs;
    my $data = shift @logs;
    my $link = delete $otherLinks{$logId} or next;
    $link->{URL} .= $query if $hasLinkId->($data);
  }
}
### パートナーデータ共通処理 --------------------------------------------
sub setupPartnerDataCommon {
  my ($pc, %OPT) = @_;
  require $set::lib_convert if !$::in{url};

  foreach my $num (1 .. $OPT{max}){
    my $urlKey  = "partner${num}Url";
    my $autoKey = "partner${num}Auto";
    next if !$pc->{$urlKey} || !$pc->{$autoKey};
    my %pr = loadPartnerData($pc->{$urlKey});

    if(!$pr{_error} && !$pr{convertSource}){
      $pr{_error} = "データの読み込みに失敗しました。";
    }
    if($pr{_error}){
      $pc->{"p${num}_error"} = $pr{_error};
      next;
    }
    if($pr{ver} && $OPT{updateSub} && ref $OPT{updateSub} eq 'CODE'){
      %pr = $OPT{updateSub}->(\%pr);
    }
    if($::in{log}){
      my $test;
      my $maxCount = $pr{imageMaxCount} || $set::image_maxcount;
      foreach (qw/image imageUpdate imageURL imagePath imageData imageFit imagePercent imagePositionX imagePositionY imageCopyright imageCopyrightURL imageSpoiler words wordsX wordsY/){
        foreach my $s ('', 2 .. $maxCount){
          $pc->{"p${num}_$_$s"} = $pr{$_.$s};
          $test .= "p${num}_$_$s, ";
        }
      }
      $pc->{"p${num}_mainImage"} = $pr{mainImage};
    }
    else {
      $pc->{"p${num}_".$_} = $pr{$_} foreach keys %pr;

      if($OPT{onPartner} && ref $OPT{onPartner} eq 'CODE'){
        $OPT{onPartner}->($pc, \%pr, $num);
      }
      if($pr{forbidden} && $OPT{onForbidden} && ref $OPT{onForbidden} eq 'CODE'){
        $OPT{onForbidden}->($pc, \%pr, $num);
      }
    }
  }
  foreach my $num (1 .. $OPT{max}){
    if($pc->{"p${num}_mainImage"} > 1){
      my $suffix = imageSuffix($pc->{"p${num}_mainImage"});
      foreach my $key (qw/image imageUpdate imageURL imagePath imageData imageFit imagePercent imagePositionX imagePositionY imageCopyright imageCopyrightURL imageSpoiler words wordsX wordsY/){
        $pc->{"p${num}_$key"} = $pc->{"p${num}_$key$suffix"};
      }
    }

    next if !$pc->{"p${num}_imageURL"};
    $pc->{"p${num}_imageSrc"} = $pc->{"p${num}_imageURL"};
    $pc->{images} .= "'p${num}': \"".($pc->{modeDownload} ? partnerImageToBase64($pc, $num) : $pc->{"p${num}_imageURL"})."\", ";
    if($pc->{"p${num}_imageFit"} eq 'percentY'){
      $pc->{"p${num}_imageFit"} = 'auto '.$pc->{"p${num}_imagePercent"}.'%';
    }
    elsif($pc->{"p${num}_imageFit"} =~ /^percentX?$/){
      $pc->{"p${num}_imageFit"} = $pc->{"p${num}_imagePercent"}.'%';
    }
    if($pc->{"p${num}_imageCopyrightURL"}){
      $pc->{"p${num}_imageCopyright"} = "<a href=\"$pc->{\"p${num}_imageCopyrightURL\"}\" target=\"_blank\">".($pc->{"p${num}_imageCopyright"}||$pc->{"p${num}_imageCopyrightURL"})."</a>";
    }
  }
  foreach my $num (1 .. $OPT{max}){
    setColors($pc, "p${num}_");
    setFont($pc, "p${num}_");
  }
}

### データ取得 --------------------------------------------------
sub loadSheetData {
  my %pc;
  my $dir = $set::char_dir;
  ## データ読み込み
  if($::in{id}){
    my $datatype = ($::in{log}) ? 'logs' : 'data';
    my @lines = readSheetRecordLines($dir, $file, $datatype, $::in{log});
    foreach (@lines){
      chomp $_;
      my ($key, $value) = split(/<>/, $_, 2);
      $pc{$key} = $value if $value ne '';
    }

    if($::in{log}){
      # 閲覧制限・画像関係は最新のものを適用
      my %imageNotsets = map {
        my $suffix = imageSuffix($_);
        "$suffix" => ($pc{"image$suffix"} ? 0 : 1)
      } 1 .. $set::image_maxcount;

      %pc = (%pc, getLatestData($dir, $file, latestDataKeysForLog()));
      # 「画像がない」状態だけ当時を反映
      foreach my $suffix (keys %imageNotsets) {
        delete $pc{"image$suffix"} if $imageNotsets{$suffix};
      }
    }
  }
  ## データ読み込み：コンバート
  elsif($::in{url}){
    %pc = %convData;
    $pc{hide} = 1;
    if(!$convData{ver}){
      require $set::lib_calc_char;
      %pc = dataCalc(\%pc);
    }
    delete $pc{yourAuthor};
  }

  ##
  if(!$::in{checkView} && (
    ($pc{protect} eq 'none') || 
    ($author && ($author eq $LOGIN_ID || $set::masterid eq $LOGIN_ID))
  )){
    $pc{yourAuthor} = 1;
  }
  if(!$pc{protect} || $pc{protect} eq 'password'){
    $pc{reqdPassword} = 1;
  }

  if($::in{mode} eq 'download'){
    $pc{modeDownload} = 1;
  }

  ## キャラクター画像
  $pc{mainImage} ||= 1;
  if($pc{ver} || !$pc{convertSource}) {
    $pc{images} = '';
    $pc{imageLayouts} = '';
    my %layouts;
    my $maxCount = $pc{imageMaxCount} || $set::image_maxcount || 1;
    foreach my $imageNo (1 .. $maxCount){
      my $suffix = imageSuffix($imageNo);
      next unless $pc{"image$suffix"};
      next if $pc{"imageHide$suffix"};

      my $update = $pc{"imageUpdate$suffix"};
      my $src = $pc{convertSource} ? $pc{"imageURL$suffix"} : "./?id=$::in{id}&mode=image&imageNo=$imageNo&cache=$update";

      if($pc{"imageFit$suffix"} eq 'percentY'){
        $pc{"imageFit$suffix"} = 'auto '.$pc{"imagePercent$suffix"}.'%';
      }
      elsif($pc{"imageFit$suffix"} =~ /^percentX?$/){
        $pc{"imageFit$suffix"} = $pc{"imagePercent$suffix"}.'%';
      }
      elsif(!$pc{"imageFit$suffix"}){
        $pc{"imageFit$suffix"} = 'cover';
      }

      if($pc{"imageCopyrightURL$suffix"}){
        $pc{"imageCopyright$suffix"} = qq|<a href="$pc{"imageCopyrightURL$suffix"}" target="_blank">|
          . (unescapeTags($pc{"imageCopyright$suffix"}) || $pc{"imageCopyrightURL$suffix"})
          . "</a>";
      }
      else { $pc{"imageCopyright$suffix"} = unescapeTags($pc{"imageCopyright$suffix"}) }

      $pc{images} .= qq|$imageNo: "|.($pc{modeDownload} ? sheetImageToBase64($dir, $file, $pc{"image$suffix"}, $suffix) : $src).'", ';
      my @words = renderWords(
        unescapeTags($pc{"words$suffix"}),
        $pc{"wordsX$suffix"},
        $pc{"wordsY$suffix"}
      );
      $layouts{$imageNo} = {
        fit => $pc{"imageFit$suffix"},
        X => $pc{"imagePositionX$suffix"}."%",
        Y => $pc{"imagePositionY$suffix"}."%",
        spoiler => $pc{"imageSpoiler$suffix"},
        copyright => ($pc{"imageCopyright$suffix"} || ''),
        words  => ($words[0] || ''),
        wordsPosition => join(';', $words[1],$words[2]),
      };
    }
    $pc{imageLayouts} = %layouts ? JSON::PP->new->canonical(1)->encode(\%layouts) : "{}";


    my $mainSuffix = imageSuffix($pc{mainImage});
    if(!$pc{"image$mainSuffix"}){
      foreach my $imageNo (1 .. $maxCount){
        my $suffix = imageSuffix($imageNo);
        if($pc{"image$suffix"}){
          $pc{mainImage} = $imageNo;
          $mainSuffix = $suffix;
          last;
        }
      }
    }
    $pc{image} = $pc{"image$mainSuffix"};
    $pc{imageFit} = $pc{"imageFit$mainSuffix"};
    $pc{imagePositionX} = $pc{"imagePositionX$mainSuffix"};
    $pc{imagePositionY} = $pc{"imagePositionY$mainSuffix"};
    $pc{imageCopyright} = $pc{"imageCopyright$mainSuffix"};
    $pc{imageSpoiler} = $pc{"imageSpoiler$mainSuffix"};
    $pc{words} = $pc{"words$mainSuffix"};
    $pc{wordsX} = $pc{"wordsX$mainSuffix"};
    $pc{wordsY} = $pc{"wordsY$mainSuffix"};

    if($pc{image}) {
      if($pc{convertSource}) {
        $pc{imageSrc} = $pc{"imageURL$mainSuffix"};
      }
      else {
        $pc{imageSrc}    =     qq|./?id=$::in{id}&mode=image&imageNo=$pc{mainImage}&cache=$pc{"imageUpdate$mainSuffix"}|;
        $pc{imageURL}    = url().qq|?id=$::in{id}&mode=image&imageNo=$pc{mainImage}&cache=$pc{"imageUpdate$mainSuffix"}|;
        $pc{imageOgpURL} = url().qq|?id=$::in{id}&mode=ogp-image&imageNo=$pc{mainImage}&cache=$pc{"imageUpdate$mainSuffix"}| unless $pc{imageSpoiler};
      }
    }
  }
  elsif($pc{convertSource}) {
    $pc{imageSrc} = $pc{imageURL};
    $pc{images} = qq|1: "$pc{imageURL}"|;
  }

  ## 

  return %pc;
}

sub viewNotFound { #v1.14/v1.20のコンバート処理
  my $dir = $set::char_dir;
  if(!$::in{log} && $file =~ /^(.+)\/(.+?)$/){
    my $user = $1;
    my $file = $2;
    if(-d "${dir}${file}"){
      if(!-d "${dir}${user}"){ mkdir "${dir}${user}" or error("500:データディレクトリの作成に失敗しました。"); }
      rename("${dir}${file}", "${dir}${user}/${file}");
      print "Location:./?id=$::in{id}\n\n";
      exit;
    }
  }
}

### テンプレート操作 --------------------------------------------------
my $template;
sub setupViewTemplate {
  my (%args) = @_;

  my $game =  (exists $set::lib_type{$type}) ? $set::lib_type{$type}{game} || $set::game : $set::game;

  $template = HTML::Template->new(
    filename  => $set::skin_sheet,
    utf8 => 1,
    path => ['./', $::core_dir."/skin/$game", $::core_dir."/skin/_common", $::core_dir],
    search_path_on_include => 1,
    die_on_bad_params => 0,
    die_on_missing_include => 0,
    case_sensitive => 1,
    global_vars => 1,
    loop_context_vars => 1,
  );

  $template->param(title => $set::title);
  $template->param(coreDir => $::core_dir);
  $template->param(gameDir => $game);
  $template->param(sheetCssDir => $args{sheetCssDir} // $game);
  
  $template->param(mode => $::in{mode});

  $template->param(sheetType => (exists $set::lib_type{$type}) ? $set::lib_type{$type}{sheetType} : 'chara' );
  $template->param(generateType => $args{generateType} // '');
  $template->param(defaultImage => $args{defaultPieceImage} // qq|$::core_dir/skin/$game/img/default_pc.png|);

  $template->param(logId => $::in{log});

  $template->param(canonicalURL => url(-full => 1, -query => 0) . "?id=$::in{id}");

  $template->param(LOGIN_ID => $LOGIN_ID);

  return $template;
}
## 最終アウトプット
sub printFinalizedView {
  $template->param(error => $main::login_error);
  $template->param(ver => $::ver);
  # 表示用の文字参照を戻し、OGP属性ではテンプレート側でエスケープする。
  $template->param(
    ogTitleName => CGI::unescapeHTML($template->param('titleName') // ''),
    ogDescript => CGI::unescapeHTML($template->param('ogDescript') // ''),
  );
  my $viewURL = sheetViewURL(includeRecord => 1, checkView => 0);
  # 旧来の外部ツールは ./ で始まる href を HTML ソースから直接取得する。
  $template->param(
    ogUrl            => url().$viewURL,
    jsonExportURL    => './'.$viewURL.'&mode=json',
    paletteExportURL => './'.sheetViewURL(checkView => 0).'&mode=palette',
  );
  if($::pc{forbidden} && $::pc{yourAuthor}){
    $template->param(checkViewURL => sheetViewURL(includeRecord => 1, checkView => 1));
  }

  print "Content-Type: text/html; charset=utf-8\n\n";
  if($::pc{modeDownload}){
    if($::pc{forbidden} && $::pc{yourAuthor}){ $template->param(forbidden => ''); }
    print downloadModeSheetConvert( outputTemplate($template) );
  }
  else {
    print outputTemplate($template);
  }
}

### メニュー --------------------------------------------------
sub setSheetMenu {
  return if $::pc{modeDownload};

  my @menu = ();
  push(@menu, { TEXT => '', ICON => 'arrow_top_left', TYPE => "href", VALUE => './'.($type ? "?type=$type" : '') });
  push(@menu, @_);
  if($::in{url}){ # コンバートビュー
    my $sourceURL = $::in{url};
    if(defined $recordLinkId){
      $sourceURL =~ s/#.*\z//;
      $sourceURL = sheetURLWithRecord($sourceURL, $recordLinkId);
    }
    push(@menu, { TEXT => 'コンバート', ICON => 'input', TYPE => "href", VALUE => './?mode=convert&url='.CGI::escape($sourceURL) });
  }
  else {
    if($::in{log}){ # 過去ログ
      unless($::pc{forbiddenMode}){
        push(@menu, { TEXT => '出力' , ICON => 'output', TYPE => "onclick", VALUE => "downloadListOn()" });
      }
      push(@menu, { TEXT => '過去ログ', ICON => 'history', TYPE => "onclick", VALUE => 'loglistOn()' });
      if($::pc{reqdPassword}){ push(@menu, { TEXT => '復元', ICON => 'restore_page',  TYPE => "onclick", VALUE => "editOn()" }); }
      else                   { push(@menu, { TEXT => '復元', ICON => 'restore_page',  TYPE => "href" , VALUE => "./?mode=edit&id=$::in{id}&log=$::in{log}" });
      }
    }
    else { #通常
      unless($::pc{forbiddenMode}){
        if($template->param('generateType')){
          push(@menu, { TEXT => 'パレット', ICON => 'speaker_notes', TYPE => "onclick", VALUE => "chatPaletteOn()" });
        }
        push(@menu, { TEXT => '出力'    , ICON => 'output',  TYPE => "onclick", VALUE => "downloadListOn()" });
        push(@menu, { TEXT => '過去ログ', ICON => 'history', TYPE => "onclick", VALUE => "loglistOn()" });
      }
      if($::pc{reqdPassword}){ push(@menu, { TEXT => '編集', ICON => 'edit_document', SIZE=> 'large', TYPE => "onclick", VALUE => "editOn()" }); }
      else                   { push(@menu, { TEXT => '編集', ICON => 'edit_document', SIZE=> 'large', TYPE => "href"   , VALUE => "./?mode=edit&id=$::in{id}" }); }
    }
  }

  $template->param(Menu => createSheetMenu(@menu));
}

sub createSheetMenu {
  my @menu = @_;
  foreach my $line (@menu){
    if (length($line->{TEXT}) >= 4){ $line->{TEXT} = "<span>$line->{TEXT}</span>" }
  }
  return \@menu;
}

### バックアップ一覧 --------------------------------------------------
sub getLogList {
  my $dir  = shift;
  my $file = shift;
  if(!sheetFileExists($dir, $file, 'log-list.cgi')){ checkLogFile("${dir}${file}",'view'); }
  my @lines = reverse readSheetFileLines($dir, $file, 'log-list.cgi');
  my @logs; my $selectedname;
  foreach (@lines){
    chomp;
    my ($date, $epoc, $name) = split('<>', $_, 3);
    
    my ($selected, $query, $text);
    if($date eq 'latest'){
      $selected = (!$::in{log} ? 1 : 0);
      $text     = ($name ? "<b>$name</b>":'') . '最新: ' .epocToDate($epoc);
    }
    else {
      (my $dateview = $date) =~ s/(\d{4}-\d{2}-\d{2})-(\d{2})-(\d{2})/$1 $2:$3/g;
      $selected = ($date eq $::in{log} ? 1 : 0);
      $query    = "&log=$date";
      $text     = ($name ? "<b>$name</b>":'') .epocToDate($epoc);
    }
    push(@logs, { "SELECTED"  => ($selected ? 'selected' : ''), "URL"  => $query, "DATE" => $text, "LOG_ID" => $date });
    if($selected){ $selectedname = $name }
  }
  return $selectedname, \@logs;
}
### カラー出力 --------------------------------------------------
sub setColors {
  my ($pc, $type) = @_;
  setDefaultColors($pc, $type);
  $pc->{$type.'colorBaseBgS'} = $pc->{$type.'colorBaseBgS'} * 0.7;
  $pc->{$type.'colorBaseBgL'} = 100 - $pc->{$type.'colorBaseBgS'} / 6;
  $pc->{$type.'colorBaseBgD'} = 15;
}
### フォント出力 --------------------------------------------------
sub setFont {
  my ($pc, $type) = @_;
  if($pc->{$type.'nameFont'}){
    foreach (@set::googlefonts){
      if($_->[0] eq $pc->{$type.'nameFont'}){
        $pc->{$type.'nameFontUrl'} = $pc->{$type.'nameFont'} =~ s/ /+/gr;
        if($_->[1] =~ /^[0-9]+$/){ $pc->{$type.'nameFontUrl'} .= ":wght@".$_->[1] }
        $pc->{$type.'nameFontWeight'} = $_->[1];
        last;
      }
    }
  }
}
### 伏せ文字 --------------------------------------------------
sub noiseText {
  my $min = shift;
  my $max = shift || $min;
  my $length = $min + (int rand($max - $min + 1));
  my @seed = split(//, '██████████▇▆▅▄▃▂▚▞▙▛▜▟');
  my $text;
  foreach (1 .. $length) {
    $text .= @seed[int rand(scalar @seed)];
  }
  return $text;
}
sub noiseTextTag {
  my $text = shift;
  $text =~ s/<br>/\n/g;
  $text =~ s/^[█▇▆▅▄▃▂▚▞▙▛▜▟\n\s]+$/<span class="censored">$&<\/span>/s;
  $text =~ s/\n/<br>/g;
  return $text;
}
sub isNoiseText {
  my $text = shift;
  return $text =~ /^[█▇▆▅▄▃▂▚▞▙▛▜▟\n\s]+$/ ? 1 : undef;
}
### キャラクター名 --------------------------------------------------
sub renderCharacterName {
  my $name = shift;
  my $ruby = shift;
  $name = insertWbr($name);
  if($name ne '' && $ruby ne '') {
    return "<ruby><rp>｜</rp>${name}<rp>《</rp><rt>${ruby}</rt><rp>》</rp></ruby>"
  }
  return $name;
}
### <wbr>挿入 --------------------------------------------------
sub insertWbr { #固有名詞向け
  my $name = shift;
  $name =~ s#[･・＝／”＞]#$&<wbr>#g;
  $name =~ s#[+＋*＊@＠“＜]#<wbr>$&#g;
  return $name;
}
#sub insertWbrLineBreak { #強引に禁則処理する
#  my $text = shift;
#  $text =~ s#((?:\G|>)[^<]*?)([+\-*/]?[0-9a-zA-Z]+)#$1<wbr>$2#g;
#  $text =~ s#((?:\G|>)[^<]*?)([^0-9a-zA-Z\s][,.、。)）\]］}｝、〕〉》」』】〙〗〟’”｠»ゝゞーァィゥェォッャュョヮヵヶぁぃぅぇぉっゃゅょゎゕゖㇰㇱㇲㇳㇴㇵㇶㇷㇸㇹㇷ゚ㇺㇻㇼㇽㇾㇿ々〻～!！?？･・:;]{1,3})#$1<span class="nowrap">$2</span>#g;
#  return $text;
#}
### セリフ --------------------------------------------------
sub renderWords {
  my ($words, $x, $y) = @_;
  $words =~ s/<br>/\n/g;
  $words =~ s/“/〝/g;
  $words =~ s/”/〟/g;
  $words =~ s/^([「『（〝])/<span class="brackets">$1<\/span>/gm;
  $words =~ s/(.+?(?:[，、。？」』）〟]|$))/<span>$1<\/span>/g;
  $words =~ s/\n<span>　/\n<span>/g;
  $words =~ s/\n/<br>/g;
  $x = $x eq '左' ? 'left:0;' : 'right:0;';
  $y = $y eq '下' ? 'bottom:0;' : 'top:0;';
  return $words, $x, $y;
}
### セッション履歴 --------------------------------------------------
# 数字列を成形する
sub formatHistoryFigures {
  my $text = shift;
  $text =~ s/[0-9]+/commify($&);/ge;
  $text =~ s#[0-9,]+#<span class="number">$&</span><wbr>#g;
  return $text;
}
### 括弧に囲まれているか判断 --------------------------------------------------
sub isBracketed {
  return ($_[0] // '') =~ /\A(?:\(.*\)|\[.*\]|\{.*\}|（.*）|［.*］|｛.*｝|「.*」|『.*』|【.*】|〔.*〕|〈.*〉|《.*》)\z/s;
}
### TMPL_LOOP用ハッシュに変換 --------------------------------------------------
sub fieldsToHash {
  my $prefix = shift;
  my %print;
  $print{uc $_} = $::pc{"$prefix$_"} for @_;
  return %print;
}

### ダウンロード用 --------------------------------------------------
sub downloadModeSheetConvert {
  my $sheet = shift;
  $sheet =~ s#<link rel="stylesheet" data-dl href="(.+?)(\?.+?)?">#"<style>\n".styleToHtml($1)."\n</style>"#gie;
  $sheet =~ s#<script data-dl src="(.+?)(\?.+?)?"></script>#"<script>\n".styleToHtml($1)."\n</script>"#gie;
  $sheet =~ s{ href="\./.*?"}{}gi;
  return $sheet;
}
sub styleToHtml {
  my $output;
  open(my $FH, '<', $_[0]);
  $output .= $_ foreach <$FH>;
  close($FH);
  
  (my $dir = $_[0]) =~ s#/[^/]+?$##;
  $output =~ s{url\((.+?\.(?:png|jpg|gif|webp))\)/\* DL:(.+?) \*/}{$2}gi;
  $output =~ s{url\((.+?\.(?:png|jpg|gif|webp))\)}{"url(".urlToBase64("$dir\/$1").")"}gie;
  return "$output";
}
use MIME::Base64;
sub sheetImageToBase64 {
  my ($dir, $file, $ext, $suffix) = @_;
  $suffix //= '';
  my $binary = readSheetFileBinary($dir, $file, "image$suffix.$ext");
  return binaryToImageBase64($binary, $ext) if defined $binary;
  return urlToBase64("${dir}${file}/image$suffix.$ext", $ext);
}
sub binaryToImageBase64 {
  my ($binary, $ext) = @_;
  if ($ext eq "jpg") { $ext ="jpeg"; }
  my $base64 = encode_base64($binary, '');
  return "data:image/$ext;base64,$base64";
}
sub partnerImageToBase64 {
  my ($pc, $num) = @_;
  my $ext = $pc->{"p${num}_image"};
  my $binary = $pc->{"p${num}_imageData"};
  return binaryToImageBase64($binary, $ext) if defined $binary;
  return urlToBase64($pc->{"p${num}_imagePath"}, $ext) if $pc->{"p${num}_imagePath"};
  return $pc->{"p${num}_imageURL"};
}
sub urlToBase64 {
  my $url = shift;
  my $ext = shift;
  $url =~ s#\?.*?$##;
  if(!$ext){
    ($ext = $url) =~ s/^.+\.(png|jpg|gif|webp)$/$1/;
    if ($ext eq "jpg") { $ext ="jpeg"; }
  }
  open(my $IMG, '<', "$url");
  binmode $IMG;
  my $binary; my $buffer;
  while(read($IMG, $buffer, 2048)) { $binary .= $buffer }
  close($IMG);
  return binaryToImageBase64($binary, $ext);
}

1;
