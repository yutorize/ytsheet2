################## 更新フォーム ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";
use JSON::PP;

our $LOGIN_ID = check;

our $mode = $::in{mode};
$::in{log} ||= $::in{backup};

if($set::user_reqd && !$LOGIN_ID){ error('401:ログインしていません。'); }
### type判別 --------------------------------------------------
my $type = $::in{type};

my $file; my $author;
my $imageRevision;
our %convData = ();

if($::in{url}){
  eval { require $set::lib_convert; };
  %convData = importSheetData($::in{url});
}
elsif($::in{file}){
  my $data; my $buffer; my $i;
  while(my $bytesread = read(param('file'), $buffer, 2048)) {
    if(!$i && $buffer !~ /^{/){ error '400:有効なJSONデータではありません。' }
    $data .= $buffer;
    $i++;
  }
  %convData =  %{ decode_json($data) };
}
elsif($::in{json}){
  %convData =  %{ decode_json($::in{json}) };
}
elsif($::in{backupJSON}){
  %convData =  %{ decode_json($::in{backupJSON} ) };
}
elsif($mode eq 'convert') {
  error('400:URLが入力されていない、または、ファイルが選択されていません。');
}

if($mode eq 'edit'){
  ($file, $type, my $user) = authSheet($::in{id},$::in{pass},$LOGIN_ID);
  unless($file){ loginError(); }
  if($::in{overwrite}){
    my $targetType = $type // '';
    my $sourceType = $convData{type} // '';
    error('400:現在のシートと同じ種別のデータを指定してください。')
      if ($targetType eq 'd' || $sourceType eq 'd') && $sourceType ne $targetType;
  }
  $file = ($user ? "_${user}/" : 'anonymous/') . $file;
}
elsif($mode eq 'copy'){
  ($file, $type, $author) = (findSheet($::in{id}))[0..2];
}
elsif($mode eq 'convert'){
  $type = $convData{type};
}

changeFileByType($type);

### キャパシティチェック --------------------------------------------------
my $attentionOfCapacity;
if(!$LOGIN_ID && $mode =~ /^(?:blanksheet|copy|convert)$/){
  my $max_files = 32000;
  opendir my $dh, "${set::char_dir}anonymous/";
  my $num_files = () = readdir($dh);
  $num_files += -2;
  if($num_files >= $max_files){
    error("503:現在、サーバーの許容量の都合により、ユーザーアカウントに紐づけされていないシートを新規作成できません。<br>アカウント登録・ログインをしてから作成を行ってください。<br>（現在の非紐付けシート総数: $num_files/$max_files 件）");
  }
  elsif ($num_files >= $max_files - 100){
    $attentionOfCapacity = "<div class='attention left'>　ユーザーアカウントに紐づけされていないシートの数が許容上限近くです。（この画面を開いた時点の件数／上限件数: $num_files／$max_files）<br>　アカウントを作成・ログインしてから新規作成を行うことを推奨します。<br><br>　この新規シートを作成（編集）しているあいだに、（別のユーザーの新規保存によって）シートの件数が増加し上限に達すると、このシートの新規保存ができなくなる（エラーになる）ため、注意してください。<br>（一度新規保存した後は、上限に達していても、同シートの再編集・再保存は可能です）<br></div>";
  }
}

### 各ゲームシステム処理 --------------------------------------------------
require $set::lib_edit_char;

### 共通サブルーチン #################################################################################
### 簡略化系 --------------------------------------------------
sub input {
  my ($name, $type, $oninput, $other) = @_;
  if($oninput && $oninput !~ /\(.*?\)$/){ $oninput .= '()'; }
  '<input'.
  ' type="'.($type?$type:'text').'"'.
  ' name="'.$name.'"'.
  ' value="'.($_[1] eq 'checkbox' ? 1 : $::pc{$name}).'"'.
  ($other?" $other":"").
  ($type eq 'checkbox' && $::pc{$name}?" checked":"").
  ($oninput?' oninput="'.$oninput.'"':"").
  '>';
}
sub textarea {
  my ($name, $oninput, $other) = @_;
  if($oninput && $oninput !~ /\(.*?\)$/){ $oninput .= '()'; }
  '<textarea'.
      ' name="'.$name.'"'.
      ($other?" $other":"").
      ($oninput?' oninput="'.$oninput.'"':"").
      '>' . $::pc{$name} . '</textarea>';
}
sub checkbox {
  my ($name, $text, $oninput, $other) = @_;
  if($oninput && $oninput !~ /\(.*?\);?$/){ $oninput .= '()'; }
  '<label class="check-button">'.
  '<input type="checkbox"'.
  ' name="'.$name.'"'.
  ' value="1"'.
  ($::pc{$name}?" checked":"").
  ($oninput?' oninput="'.$oninput.'"':"").
  ($other?" $other":"").
  '>'.
  ($text?'<span>'.$text.'</span>':'').
  '</label>';
}
sub checkboxes {
  my $name = shift;
  my $oninput = shift;
  if($oninput && $oninput !~ /\(.*?\);?$/){ $oninput .= '()'; }
  my @data = split(/,/, $::pc{$name});
  my $out;
  foreach my $v (@_) {
    my $value = $v;
    my $view;
    if($value =~ s/=>(.*?)$//){ $view = $1 } else { $view = $value }
    $out .= '<label class="check-button">'
    . '<input type="checkbox"'
    . qq| name="${name}[]"|
    . qq| value="$value"|
    . ((any {$_ eq $value} @data) ? ' checked' : '')
    . ($oninput ? qq| oninput="$oninput"| : '')
    . qq|><span>$view</span></label>|;
  }
  return $out;
}
sub radio {
  my $name = shift;
  my $oninput = shift;
  my $value = shift;
  my $text = shift;
  my $deselectable;
  if($oninput =~ s/^deselectable,?//){ $deselectable = 1; }
  if($oninput && $oninput !~ /\(.*?\);?$/){ $oninput .= '()'; }
  '<label class="radio-button">'.
  '<input type="radio"'.
  ' name="'.$name.'"'.
  ' value="'.$value.'"'.
  ($::pc{$name} eq $value?" checked":"").
  ($oninput?' oninput="'.$oninput.'"':"").
  ($deselectable?' class="deselectable"':"").
  '>'.
  ($text?'<span>'.$text.'</span>':'').
  '</label>';
}
sub radios {
  my $name = shift;
  my $oninput = shift;
  my $deselectable;
  if($oninput =~ s/^deselectable,?//){ $deselectable = 1; }
  if($oninput && $oninput !~ /\(.*?\)$/){ $oninput .= '()'; }
  my $out;
  foreach (@_) {
    my $value = $_;
    my $view;
    if($value =~ s/=>(.*?)$//){ $view = $1 } else { $view = $value }
    $out .= '<label class="radio-button">'.
    '<input type="radio"'.
    ' name="'.$name.'"'.
    ' value="'.$value.'"'.
    ($::pc{$name} eq $value?" checked":"").
    ($oninput?' oninput="'.$oninput.'"':"").
    ($deselectable?' class="deselectable"':"").
    '><span>'.$view.'</span></label>';
  }
  return $out;
}
sub option {
  my $name = shift;
  my $HTML = '<option value="">';
  my $selected = $::pc{$name};
  foreach my $i (@_) {
    my $value;
    my $text;
    my $attr;
    if(ref $i eq 'HASH'){
      $value = $i->{value} // '';
      $text  = $i->{text}  // '';
      $attr  = $i->{attr} ? " $i->{attr}" : '';
      if($i->{label}){ $value = "LABEL=$i->{label}" }
      if($i->{close}){ $value = "GROUPCLOSE" }
    }
    else { $value = $i }

    if($value =~ /^LABEL=(.+)$/){
      $HTML .= qq|<optgroup label="$1"$attr>|;
      next;
    }
    elsif($value eq 'GROUPCLOSE') {
      $HTML .= '</optgroup>';
      next;
    }
    elsif($value =~ s/^DEF=//){
      $selected ||= $value;
      $HTML =~ s/^<option value="">//;
    }

    if($value =~ s/=>(.*?)$//){ $text = $1 }
    elsif($text eq '') { $text = $value }

    $HTML .= qq|<option value="$value"$attr|
      . ($selected eq $value ? ' selected' : '')
      . ">$text";
  }

  return $HTML;
}
sub selectBox {
  my $name = shift;
  my $func = shift;
  if($func && $func !~ /\(.*?\);?$/){ $func .= '()'; }
  my $text = '<select name="'.$name.'" oninput="'.$func.'">'.option($name, @_).'</select>';
  return $text;
}
sub selectInput {
  my $name = shift;
  my $func = shift;
  if($func && $func !~ /\(.*?\);?$/){ $func .= '()'; }
  my $text = '<div class="select-input"><select name="'.$name.'" oninput="selectInputCheck(this);'.$func.'">'.option($name, @_);
  my $hasValue = $text =~ /value="\Q$::pc{$name}\E"/;
  $text .= '<option data-free="input" value="free">その他（自由記入）';
  unless($hasValue){ $text .= '<option value="'.$::pc{$name}.'" data-free="fixed" selected>'.$::pc{$name}; }
  $text .= '</select>';
  $text .= '<input type="text" name="'.$name.'Free" list="list-'.$name.'"></div>';
  return $text;
}
sub display {
  $_[0] ? ($_[1] ? " style=\"display:$_[1]\"" : '') : ' style="display:none"'
}

### ログインエラー --------------------------------------------------
sub loginError {
  our $login_error = 'パスワードが間違っているか、<br>編集権限がありません。';
  require $set::lib_view;
  exit;
}

### データ読み込み --------------------------------------------------
sub loadSheetData {
  my @latestKeys = @_;
  my %pc;
  my %latest;
  my %requestedLatest;
  my $message;
  my $dir =  $set::char_dir;
  # フォームに引き継ぐ項目と、呼び出し元が指定した項目をまとめて読む。
  if($::in{log} || $::in{overwrite}){
    my %current = readLatestSheetData($dir, $file);
    $imageRevision = imageRevision(\%current);
    my @formKeys = (qw/protect forbidden mainImage/, latestImageKeys(\%current));
    @latest{@formKeys} = @current{@formKeys};
    @requestedLatest{@latestKeys} = @current{@latestKeys};
  }
  # コンバート用
  my $convertedName;
  if(%::convData){
    if($::in{url}){ $convertedName = qq|URLから「<a href="$::in{url}" target="_blank"><!NAME></a>」|; }
    elsif($::in{file}){ $convertedName = qq|JSONファイルから「<!NAME>」|; }
    elsif($::in{json}){ $convertedName = qq|JSONデータから「<!NAME>」|; }
  }
  # 保存 / 編集 / 複製 / コンバート
  if($::in{overwrite}){
    %pc = %::convData;
    $_ =~ s/"/&quot;/g foreach(values %pc);
    $message = qq|<div class="data-imported">${convertedName}をコンバートして現在のシート上に開きました。<br>（まだ上書きはされていません）</div>|;
    delete @pc{latestImageKeys(\%pc)};
    %pc = (%pc, %latest);
  }
  elsif($mode eq 'edit'){
    my $datatype = ($::in{log}) ? 'logs' : 'data';
    foreach (readSheetRecordLines $dir, $file, $datatype, $::in{log}){
      chomp $_;
      my ($key, $value) = split(/<>/, $_, 2);
      $pc{$key} = $value if $value ne '';
    }

    if($::in{log}){
      delete @pc{latestImageKeys(\%pc)};
      %pc = (%pc, %latest);
      $message = $pc{updateTime}.' 時点のバックアップデータから編集しています。';
    }
    $imageRevision //= imageRevision(\%pc);
    $pc{mainImage} ||= 1;
  }
  elsif($mode eq 'copy'){
    my $datatype = ($::in{log}) ? 'logs' : 'data';
    foreach (readSheetRecordLines $dir, $file, $datatype, $::in{log}){
      chomp $_;
      my ($key, $value) = split(/<>/, $_, 2);
      $pc{$key} = $value;
    }

    if($pc{forbidden}){
      if($::in{log}){
        %pc = (%pc, %latest);
      }
      unless(
        ($pc{protect} eq 'none') ||
        ($author && ($author eq $LOGIN_ID || isMasterAccount($LOGIN_ID)))
      ){
        error("403:閲覧・編集権限がありません。");
      }
    }

    deleteImageData(\%pc);
    delete $pc{protect};

    $message  = '<div class="data-imported">';
    $message .= '「<a href="./?id='.$::in{id}.'" target="_blank"><!NAME></a>」';
    $message .= 'の<br><a href="./?id='.$::in{id}.'&log='.$::in{log}.'" target="_blank">'.$pc{updateTime}.'</a> 時点のバックアップデータ' if $::in{log};
    $message .= 'を<br>コピーして新規作成します。<br>（まだ保存はされていません）';
    $message .= '</div>';
  }
  elsif($mode eq 'convert'){
    %pc = %::convData;
    deleteImageData(\%pc);
    delete $pc{protect};
    $_ =~ s/"/&quot;/g foreach(values %pc);
    if($::in{backupJSON}){
      $message = '<span class="data-imported backup-loaded">入力途中の新規シートを復元しました</span>';
    }
    else {
      $message = qq|<div class="data-imported">${convertedName}をコンバートして新規作成します。<br>（まだ保存はされていません）</div>|;
    }
  }

  if($attentionOfCapacity){
    $message = $attentionOfCapacity .($message?'<hr>':''). $message
  }
  ##
  return (\%pc, $file, $message, \%requestedLatest);
}

### トークン生成 --------------------------------------------------
sub tokenMake {
  my $scope = shift // '';
  my $token = randomId(12);

  storeToken($token, time + 86400 * 7, $scope);

  return $token;
}

### 画像データ削除 --------------------------------------------------
sub deleteImageData {
  my ($pc) = @_;
  delete @$pc{grep { /\Aimage(?:Update|URL)?[0-9]*\z/ } keys %$pc};
  delete $pc->{mainImage};
}

### 新規作成系モード判定 --------------------------------------------------
sub isNewSheet {
  return $mode =~ /^(?:blanksheet|copy|convert)$/ ? 1 : 0;
}

### 共通初期値 --------------------------------------------------
## 画像
sub setDefaultImageStyle {
  my ($pc) = @_;
  $pc->{imageFit} = ($pc->{imageFit} eq 'percent') ? 'percentX' : $pc->{imageFit};
  $pc->{imagePercent}   //= '200';
  $pc->{imagePositionX} //= '50';
  $pc->{imagePositionY} //= '50';
}
## セリフ
sub setDefaultWordsPosition {
  my ($pc) = @_;
  $pc->{wordsX} ||= '右';
  $pc->{wordsY} ||= '上';
}

### カスタマイズされた初期値の反映 --------------------------------------------------
sub applyCustomizedInitialValues {
  my %pc = %{shift;};
  my $_type = shift;
  $_type //= $pc{type};
  $_type //= '';

  if (%set::customizedInitialValues && $set::customizedInitialValues{$_type}) {
    my %values = %{$set::customizedInitialValues{$_type}};

    foreach (keys %values) {
      $pc{$_} = $values{$_};
    }
  }

  return %pc;
}

### メッセージの <!NAME> 展開 --------------------------------------------------
sub applyMessageName {
  my ($message, $name) = @_;
  return $message if !$message;
  $name ||= '無題';
  $name = removeTags unescapeTags($name);
  $message =~ s/<!NAME>/$name/g;
  return $message;
}

### 編集画面の共通開始骨格（head〜form開始） --------------------------------------------------
sub renderEditPageStart {
  my (%opt) = @_;
  my $title      = $opt{title}      // '編集';
  my $headerMenu = $opt{headerMenu} // '';
  my $extraCss   = $opt{extraCss}   // '';
  my $extraJsTop = $opt{extraJsTop} // '';
  my $extraJsMid = $opt{extraJsMid} // '';

  my $game =  (exists $set::lib_type{$type}) ? $set::lib_type{$type}{game} || $set::game : $set::game;
  my $systemId = (exists $set::lib_type{$type}) ? $set::lib_type{$type}{systemId} || $set::system_id : $set::system_id || $game;
  my $type = $::pc{type} // $::in{type} // '';
  my $sheetType = $set::lib_type{$type}{sheetType} || 'chara';
  my $base64Mode = $set::base64mode || 0;
  my $editJsMtime = (stat("$::core_dir/lib/edit.js"))[9] // 0;

  return <<~"HTML";
  Content-Type: text/html; charset=utf-8\n
  <!DOCTYPE html>
  <html lang="ja">
  <head>
    <meta charset="UTF-8">
    <meta name="robots" content="noindex">
    <meta name="viewport" content="width=device-width,initial-scale=1.0">
    <title>@{[ $::in{mode} eq 'edit' ? "編集：$title" : '新規作成']} - $set::title</title>
    <link rel="stylesheet" media="all" href="$::core_dir/skin/_common/css/base.css?$::ver">
    <link rel="stylesheet" media="all" href="$::core_dir/skin/_common/css/sheet.css?$::ver">
    <link rel="stylesheet" media="all" href="$::core_dir/skin/$game/css/theme.css?$::ver">
    <link rel="stylesheet" media="all" href="$::core_dir/skin/$game/css/$sheetType.css?$::ver">
    <link rel="stylesheet" media="all" href="$::core_dir/skin/_common/css/edit.css?$::ver">
    <link rel="stylesheet" media="all" href="$::core_dir/skin/$game/css/edit.css?$::ver">
    $extraCss
    <script src="$::core_dir/skin/_common/js/lib/Sortable.min.js"></script>
    <script src="$::core_dir/skin/_common/js/lib/compressor.min.js"></script>
    $extraJsTop
    @{[ $set::lib_js_consts ? qq|<script src="./?mode=js-consts&ver=$::ver"></script>| : '' ]}
    <script src="$::core_dir/lib/edit.js?$::ver-$editJsMtime" defer></script>
    <script src="$::core_dir/lib/$game/edit-$sheetType.js?$::ver" defer></script>
    $extraJsMid
    <script src="$::core_dir/skin/_common/js/common.js?$::ver"></script>
    <script>
      const base64Mode = $base64Mode;
      const imageUploadExtensions = @{[ JSON::PP->new->canonical->encode(imageUploadExtensions()) ]};
    </script>
  </head>
  <body id="edit" data-system="$systemId" @{[ $sheetType ? qq|data-sheet-type="$sheetType"| : '' ]}>
    <div id="loading"><div id="loading-animation"></div></div>
    <header>
      <h1>$set::title</h1>
    </header>
    <main>
      <article>
        <form name="sheet" method="post" action="./" enctype="multipart/form-data">
          <input type="hidden" name="ver" value="$::ver">
          <input type="hidden" name="mode" value="@{[ $::in{mode} eq 'edit' ? 'save' : 'make' ]}">
          <input type="hidden" name="type" value="$type">
          @{[ $::isNewSheet ? qq|<input type="hidden" name="_token" value="|.tokenMake().'">' : '' ]}
  HTML
}

### 編集画面の共通終端（form〜html終了） --------------------------------------------------
sub renderEditPageEnd {
  my (%opt) = @_;
  my $notes = $opt{notes} // '';
  my $extraHtml = $opt{extraHtml} // '';
  my $afterSheetHtml = $opt{afterSheetHtml} // '';
  return <<~"HTML";
          @{[ renderDecorationForm() ]}
          <input type="hidden" name="id" value="$::in{id}">
        </form>
        $afterSheetHtml
        @{[ renderDeleteForm() ]}
      </article>
      <aside id="text-rule" class="sticky-footer" style="display:none">
        <h2>
          テキスト装飾・整形ルール
          <small>（<a href="./?mode=edit-help@{[ $type ? "&type=$type" : '' ]}" target="_blank">⇒別ウィンドウで開く</a>）</small>
        </h2>
        <i class="close-button" onclick="view('text-rule')"></i>
        <div>
        @{[ renderTextRule() ]}
        </div>
      </aside>
    </main>
    <footer>
      <p class="notes">$notes</p>
      <p class="copyright">©<a href="https://yutorize.work">ゆとらいず工房</a>「ゆとシートⅡ」ver.${main::ver}</p>
    </footer>

    <dialog id="dialog-sheet-created" aria-labelledby="sheet-created-message">
      <p id="sheet-created-message">シートを作成しました。</p>
      <a>作成したシートを開く</a>
    </dialog>

    <dialog id="dialog-import-json">
      <p>別のデータを開き、このシートに上書きして編集します。<br>（未保存の編集は破棄されます）</p>
      <hr>
      <form method="post" action="./" id="form-to-import-from-url">
        <input type="hidden" name="mode" value="edit">
        <input type="hidden" name="overwrite" value="1">
        <input type="hidden" name="id" value="$::in{id}">
        <input type="hidden" name="pass" value="$::in{pass}">
        <h3>URLから</h3>
        <p>入力したURLのデータを開きます。</p>
        <input type="url" name="url" style="width:80%;" placeholder="http://..." required><input type="submit" value="開く">
      </form>
      <hr>
      <form method="post" action="./" enctype="multipart/form-data">
        <input type="hidden" name="mode" value="edit">
        <input type="hidden" name="overwrite" value="1">
        <input type="hidden" name="id" value="$::in{id}">
        <input type="hidden" name="pass" value="$::in{pass}">
        <h3>ローカルのJSONファイルから</h3>
        <p>アップロードしたJSONファイルのデータを開きます。</p>
        <input type="file" name="file" style="width:80%;" accept=".json,.txt" required><input type="submit" value="開く">
      </form>
      <hr>
      <div class="form">
        <h3>クリップボードから</h3>
        <p>クリップボードからURL/JSONを読み取りデータを開きます。</p>
        <button type="submit" id="button-to-import-from-clipboard" disabled>開く</button>
      </div>
      <hr>
      <button type="button" command="close" commandfor="dialog-import-json">キャンセル</button>
    </dialog>

    <dialog id="dialog-export-json">
      <p>現在編集中のデータをJSONファイルとしてダウンロードします。</p>
      <button onclick="exportAsJson()">ダウンロード</button>
      <button type="button" command="close" commandfor="dialog-export-json">キャンセル</button>
    </dialog>

    $extraHtml
  </body>
  </html>
  HTML
}

### 編集画面ヘッダメニュー --------------------------------------------------
sub renderEditHeaderMenu {
  my (%opt) = @_;
  my $tabsHtml = $opt{tabsHtml} // '';
  my $logQ = $::in{log} ? "&log=$::in{log}" : '';

  return <<~"HTML";
    <div id="header-menu">
      <h2><span></span></h2>
      <ul class="menu-items">
        $tabsHtml
        <li onclick="sectionSelect('color');" class="color-icon" title="シートデザインカスタム">
        <li onclick="view('text-rule')" class="help-icon" title="テキスト整形ルール">
        <li onclick="toggleNightMode()" class="nightmode-button">
        <li class="buttons">
          <ul>
            <li @{[ display ($::in{mode} eq 'edit') ]} class="view-icon" title="閲覧画面"><a href="./?id=$::in{id}"></a>
            <li @{[ display ($::in{mode} eq 'edit') ]}  class="import-icon" title="別のデータを開く"><button type="button" command="show-modal" commandfor="dialog-import-json"></button>
            <li class="export-icon" title="JSONデータを保存"><button type="button" command="show-modal" commandfor="dialog-export-json"></button>
            <li @{[ display ($::in{mode} eq 'edit') ]} class="copy" onclick="window.open('./?mode=copy&id=$::in{id}$logQ');">複製
            <li class="submit" onclick="formSubmit()" title="Ctrl+S">保存
          </ul>
        </li>
      </ul>
      <div id="save-state"></div>
    </div>
  HTML
}

### 編集保護設定ブロック --------------------------------------------------
sub renderProtectBlock {
  my (%opt) = @_;

  my $html = '';

  # 作成・編集をログインユーザーに限定している場合、保護設定欄は非表示でprotect=accountで固定
  if($set::user_reqd){
    $html .= qq|<input type="hidden" name="protect" value="account">\n|;
    $html .= qq|<input type="hidden" name="protectOld" value="$::pc{protect}">\n|;
    $html .= qq|<input type="hidden" name="pass" value="$::in{pass}">\n|;
    return $html;
  }
  # 登録キーの入力欄（設定している場合）
  if($::isNewSheet && registrationKeyRequired()){
    $html .= qq|登録キー：<input type="text" name="registerkey" required>\n|;
  }
  # 通常の表示
  $html .= qq|<details class="box" id="edit-protect" @{[$::in{mode} eq 'edit' ? '' : 'open']}>\n|;
  $html .= qq|<summary>編集保護設定</summary>\n|;
  $html .= qq|<fieldset id="edit-protect-view"><input type="hidden" name="protectOld" value="$::pc{protect}">\n|;

  if($LOGIN_ID){
    $html .= qq|<input type="radio" name="protect" value="account"|.($::pc{protect} eq 'account' ? ' checked' : '').qq|> アカウントに紐付ける（ログイン中のみ編集可能になります）<br>\n|;
  }

  $html .= qq|<input type="radio" name="protect" value="password"|.($::pc{protect} eq 'password' ? ' checked' : '').qq|> パスワードで保護 |;
  if($::in{mode} eq 'edit' && $::pc{protect} eq 'password'){
    $html .= qq|<input type="hidden" name="pass" value="$::in{pass}"><br>\n|;
  }
  else {
    $html .= qq|<input type="password" name="pass"><br>\n|;
  }

  $html .= qq|<input type="radio" name="protect" value="none"|.($::pc{protect} eq 'none' ? ' checked' : '').qq|> 保護しない（誰でも編集できるようになります）\n|;
  $html .= qq|</fieldset>\n|;
  $html .= qq|</details>\n|;

  return $html;
}

### 閲覧可否設定ブロック --------------------------------------------------
sub renderVisibilityBlock {
  return <<~"HTML";
    <dl class="box" id="hide-options">
      <dt>閲覧可否設定
      <dd id="forbidden-checkbox">
        <select name="forbidden">
          <option value="">内容を全て開示
          <option value="battle" @{[ $::pc{forbidden} eq 'battle' ? 'selected' : '' ]}>データ・数値のみ秘匿
          <option value="all"    @{[ $::pc{forbidden} eq 'all'    ? 'selected' : '' ]}>内容を全て秘匿
        </select>
      <dd id="hide-checkbox">
        <select name="hide">
          <option value="">一覧に表示
          <option value="1" @{[ $::pc{hide} ? 'selected' : '' ]}>一覧には非表示
        </select>
      <dd>※「一覧に非表示」でもタグ検索結果・マイリストには表示されます
    </dl>
  HTML
}

### グループ欄 --------------------------------------------------
sub renderGroupOptions {
  my @groups = @_ ? @_ : @set::groups;
  my $html;
  foreach (@groups){
    my $id   = @$_[0];
    my $name = @$_[2];
    my $exclusive = @$_[4];
    next if($exclusive && (!$LOGIN_ID || $LOGIN_ID !~ /^($exclusive)$/));
    $html .= '<option value="'.$id.'"'.($::pc{group} eq $id ? ' selected': '').'>'.$name.'</option>';
  }
  return $html;
}
### 行テンプレート --------------------------------------------------
sub renderTemplateLoop {
  my ($data, $callback) = @_;
  my ($id, $placeholder, $numKey, $startNum);
  if(ref $data eq 'HASH'){
    $id          = $data->{id};
    $numKey      = $data->{numKey} // undef;
    $placeholder = $data->{placeholder} // undef;
    $startNum    = $data->{startNum} // undef;
  }
  else {
    $id = $data;
  }
  $numKey      //= kebabToCamel($id).'Num';
  $placeholder //= 'TMPL';
  $startNum    //= 1;

  my $html;
  foreach my $num ($placeholder, $startNum .. $::pc{$numKey}) {
    $html .= qq|<template id="$id-template">| if $num eq $placeholder;
    $html .= $callback->($num);
    $html .= '</template>' if $num eq $placeholder;
  }
  return $html;
}
sub renderAddDelButtons {
  my ($id, $arg, $numKey) = @_;
  $numKey //= kebabToCamel($id).'Num';
  my $key = ucfirst(kebabToCamel($id));
  return '<div class="add-del-button">'
    . qq|<a onclick="add$key($arg)">▼</a>|
    . qq|<a onclick="del$key($arg)">▲</a>|
    . '</div>'
    . input($numKey, 'hidden');
}
### 複数レコードを持つシートの編集欄 --------------------------------------------------
# prepareForm が返した欄番号と、保存キーの接頭辞を受け取る入力欄の描画関数を指定する。
# HTMLの接頭辞を指定しない場合は、保存キーと同じ接頭辞を使う。
sub renderRecordList {
  my ($records, $order, $renderFields, $key) = @_;
  $key //= $records->key;
  my $label = escapePcData($records->label);
  my $placeholder = 'RECORD_NUMBER';
  local $::pc{$records->linkIdField($placeholder)} = '';
  my $help = "$key-link-id-help";
  my $hasLinkIds = $records->order(\%::pc);
  my $renderForm = sub {
    my ($number) = @_;
    my $prefix = $records->prefix($number);
    my $name = $prefix.$records->nameField();
    my $inputId = "$key-link-id-$number";
    return <<~"HTML";
    <div class="box input-data $key-form" id="$key-row$number" data-record-number="$number" data-record-name="$name" tabindex="-1">
      <h2 data-record-heading>$label $number</h2>
      @{[ $renderFields->($prefix) ]}
      <dl class="record-link-id"><dt><span id="$inputId-label">リンクID</span><dd>
        @{[ input $records->linkIdField($number), 'text', '', qq|id="$inputId" data-record-link-id aria-labelledby="$inputId-label" aria-describedby="$help" autocomplete="off" spellcheck="false"| ]}
      </dl>
    </div>
    HTML
  };
  return <<~"HTML";
  <div id="$key-records" data-record-label="$label" data-record-placeholder="$placeholder">
    <div class="box" id="$key-order" data-record-order-panel hidden>
      <h2>${label}の並べ替え</h2>
      <ul class="record-order-list" id="$key-order-list" data-record-order></ul>
    </div>
    <template data-record-order-row>
      <li>
        <span class="handle" aria-hidden="true" title="ドラッグして並べ替え">≡</span>
        <button type="button" class="record-order-name"></button>
        <button type="button" data-record-delete>削除</button>
      </li>
    </template>
    <div id="$key-forms" class="in-toc" data-content-title="${label}データ" data-record-forms>
      @{[ map { $renderForm->($_) } @$order ]}
    </div>
    <template id="$key-template" data-record-template>@{[ $renderForm->($placeholder) ]}</template>
    <p id="$help" class="record-link-id-help annotate">リンクIDは${label}が複数ある場合に、個別にデータを表示するURLのためのものです。<br>半角英数字・ハイフン・アンダーバーを使えます。<br>変更や再利用は共有済みリンクに影響します。</p>
    @{[ !$hasLinkIds ? '<p>未入力または無効なリンクIDがあります。共有済みのURLがあれば、対応する項目に同じリンクIDを入力してください。</p>' : '' ]}
    <div class="record-list-buttons">
      <button type="button" data-record-add>${label}を追加</button>
      <button type="button" id="delete-$key" data-record-delete-last @{[ @$order > 1 ? '' : 'disabled' ]}>最後の${label}を削除</button>
      @{[ input $records->formOrderKey(), 'hidden', '', 'data-record-form-order' ]}
      @{[ input $records->lastNumberKey(), 'hidden', '', 'data-record-last-number' ]}
    </div>
  </div>
  HTML
}
### 画像欄 --------------------------------------------------
sub renderImageForm {
  my ($imageMaxSize, $imageMaxCount) = getImageUploadLimits('chara');
  my $imageMaxSizeView = formatImageMaxSize($imageMaxSize);
  my @imageSlots = isNewSheet() ? (1 .. $imageMaxCount) : imageSlotNumbers(\%::pc, $imageMaxCount);
  $::pc{mainImage} = mainImageSlot(\%::pc, @imageSlots) // ($::pc{imageHide} ? '' : 1);
  my %imageURLs;
  my $imageURLsJS;
  foreach my $n (@imageSlots){
    my $suffix = ($n == 1) ? '' : $n;
    if($::pc{'image'.$suffix}){
      $imageURLs{$n} = "./?id=$::in{id}&mode=image&imageNo=$n&cache=$::pc{'imageUpdate'.$suffix}";
    }
    else {
      $imageURLs{$n} = "";
    }
    $imageURLsJS  .= qq|$n: "$imageURLs{$n}",|;
  }
  my $emptyImageURL = 'data:image/webp;base64,UklGRhgBAABXRUJQVlA4TAwBAAAvY8AYEBK3AdCGzf//5MJWAqx0r7yycNzc9ooFE8BBxtnHwG0jRVk+zOIj9h90eIABiDAr7IeFiTK24obPYciHZ18Bdyuo04LtXSSCdIohUjoFmhlB/CQCxiQjwAJ3hQpeChq11stDUBEdKxnqUi057iYUU0KWBl80RQiUAksAKuIStE6qUEo5QLOLSA5Av/MKXJeQjtFUeyiDFr2UH2EUJc9cFvrgHaGMGqOPc5PHKPN7ggEBj8r7UiWN3YnLd/tLKlkBfh5NvAZ2pIS9q5NaDtFHexmu57gG3P+eoltDoPVL2XW7QYnGOxl+EZGi8RJ3ivqDcPJbGV0m7182Dl2EaaULsEyzqfb/08MC';
  my @spoilerTypes = imageSpoilerOptions();
  return <<~"HTML";
    <div class="box" id="image" style="max-height:550px;">
      <h2>キャラクター画像</h2>
      <p>
        <a class="button" onclick="imagePositionView();wordsPreView()">画像とセリフの設定</a>
      </p>
    </div>

    <div id="image-custom" style="display:none">
      <div class="image-custom-view-area">
        <div id="image-custom-frame-S" class="image-custom-frame"><div class="image-custom-view"><b>横幅が狭い時</b></div></div>
        <div id="image-custom-frame-O" class="image-custom-frame"><div class="image-custom-view"><b>OGP <small>※シートURLをSNS等に貼った際に表示</small></b></div></div>
        <div id="image-custom-frame-M" class="image-custom-frame"><div class="image-custom-view"><b>標準の比率 <small>※縦横比は適宜変動します</small></b><div class="words" id="words-preview"></div><div id="image-copyright-preview"></div></div>
          @{[ input "editingImagePositionY",'range','imagePosition','step="0.001"' ]}
          @{[ input "editingImagePositionX",'range','imagePosition','step="0.001"' ]}
        </div>
      </div>
      <div class="image-custom-form">
        $set::img_notice
        <h3>画像選択</h3>
        <p>
          プレビューエリアに画像ファイルをドロップ、<br>
          または画像を選択<br>
        </p>
          @{[
            join '', map {
              my $suffix = imageSuffix($_);
              qq#<div><label>画像$_: <input type="file" accept="image/*" name="imageFile$suffix" onchange="imagePreView(this.files[0], $imageMaxSize, $_)"></label></div>#
            } 1 .. $imageMaxCount
          ]}
        <p>
          ※ ファイルサイズ @{[ $imageMaxSizeView ]} までの JPG/PNG/GIF/WebP
          <small>（上限を超える画像やほかの形式の画像はWebPへの変換を試み、必要に応じて縮小します）</small>
        </p>
        @{[ defined $imageRevision ? qq|<input type="hidden" name="editingImageRevision" value="$imageRevision">| : '' ]}
        <div id="image-select-buttons">
          @{[
            join '', map {
              my $n = $_;
              my $suffix = imageSuffix($n);
              my $selected = ($::pc{mainImage} eq $n) ? 'selected' : '';
              <<~"HTM";
                <div class="image-select-block" data-num="$n">
                  @{[ input "image$suffix",'hidden','','class="image-ext"' ]}
                  @{[ input "imageUpdate$suffix",'hidden' ]}
                  @{[ checkbox "imageDelete$suffix","削除" ]}
                  <label class="image-select" onclick="switchImageLayoutConfig($n)">
                    <span>画像$n</span>
                    <span class="check"><input type="radio" name="imageEditing" @{[ $n eq $::pc{mainImage} ? 'checked' : '' ]}></span>
                    <img src="@{[ $imageURLs{$n} || $emptyImageURL ]}" style="width:100px;height:100px;object-fit:contain;" data-num="$n" class="$selected">
                  </label>
                  @{[ radio "mainImage", "checkMainImage($n)", $n, 'メイン画像' ]}
                  @{[ checkbox "imageHide$suffix", '非表示' ]}
                  @{[ selectBox "imageSpoiler$suffix", "", 'DEF==>スポイラー設定▼', @spoilerTypes ]}
                </div>
              HTM
            } @imageSlots
          ]}
        </div>
        <ul class="annotate">
          <li>画像を複数登録している場合、<b>メイン画像</b>に設定した画像が、シートの最初の表示やOGPに使用されます。<br>
              それ以外の画像は、シート内の切り替えボタンで表示されます。
          <li>画像を<b>非表示</b>に設定した場合、シートの表示やOGPには使用されません。（画像へのアクセス自体は可能です）
          <li>スポイラー設定をすると、画像にぼかしがかかります。（クリックでぼかしが解除されます）
        </ul>
        <script>
          const imageType = 'character';
          const imageUpdate = '$::pc{imageUpdate}';
          const savedImageURLs = { $imageURLsJS };
          const emptyImageURL = '$emptyImageURL';
          // ドラッグ＆ドロップで画像アップ
          document.getElementById('image-custom').addEventListener('dragover',function(e){
            e.preventDefault();
          });
          document.getElementById('image-custom').addEventListener('drop',function(e){
            e.preventDefault();
          });
          document.querySelector('.image-custom-view-area').addEventListener('drop', function (e) {
            const imageNo = editingImageNo || Number(form.mainImage?.value || 1);
            handleImageDrop(e, imageNo);
          });

          // ホイールで拡大率調整
          const mainArea = document.querySelector('#image-custom-frame-M .image-custom-view');
          document.querySelector('.image-custom-view-area').addEventListener('wheel', function (e) {
            e.preventDefault();
          });
          mainArea.addEventListener('wheel', function (e) {
            const previous = imageLayoutValues();
            const obj = form.editingImagePercent;
            if     (e.deltaY > 0){ obj.value = Number(obj.value)+10 }
            else if(e.deltaY < 0){ obj.value = Number(obj.value)-10 }
            if(obj.value < 0){ obj.value = 0 }
            imageDragPointSet();
            imagePosition();
            notifyImageLayoutChange(previous);
          });

          // ドラッグで位置調整
          let pointWidth  = 1;
          let pointHeight = 1;
          mainArea.addEventListener('mousedown' , function (e) { imageDragStart(e); });
          mainArea.addEventListener('mousemove' , function (e) { imageDragMove(e);  });
          mainArea.addEventListener('mouseup'   , function (e) { imageDragEnd();    });
          mainArea.addEventListener('mouseleave', function (e) { imageDragEnd();    });
          mainArea.addEventListener('touchstart', function (e) { imageDragStart(e); });
          mainArea.addEventListener('touchmove' , function (e) { imageDragMove(e);  });
          mainArea.addEventListener('touchend'  , function (e) { imageDragEnd();    });
          mainArea.addEventListener('touchcancel',function (e) { imageDragEnd();    });
        </script>
        <h3>画像レイアウト</h3>
        <p>
          <b>縦基準位置</b>:<input type="number" id="image-positionY" step="0.1" min="0" max="100" onchange="imagePositionNumberToRange()">%<br>
          <b>横基準位置</b>:<input type="number" id="image-positionX" step="0.1" min="0" max="100" onchange="imagePositionNumberToRange()">%<br>
        </p>
        <p>
          <b>表示（トリミング）方式</b>：<br><select name="editingImageFit" oninput="imageDragPointSet();imagePosition()">
          <option value="cover"    @{[$::pc{editingImageFit} eq 'cover'   ?'selected':'']}>自動的に最低限のトリミング（表示域いっぱいに表示）
          <option value="contain"  @{[$::pc{editingImageFit} eq 'contain' ?'selected':'']}>トリミングしない（必ず画像全体を収める）
          <option value="percentX" @{[$::pc{editingImageFit} eq 'percentX'?'selected':'']}>任意のトリミング／横幅を基準
          <option value="percentY" @{[$::pc{editingImageFit} eq 'percentY'?'selected':'']}>任意のトリミング／縦幅を基準
          <option value="unset"    @{[$::pc{editingImageFit} eq 'unset'   ?'selected':'']}>拡大縮小せず表示（ドット絵など向き）
          </select><br>
          <small>※いずれの設定でも、クリックすると画像全体が表示されます。</small>
        </p>
        <p id="image-percent-config">
          <b>拡大率</b>：@{[ input "editingImagePercent",'number','imageDragPointSet();imagePosition','min="0"  style="width:4em;"' ]}%<br>
          <input type="range" id="image-percent-bar" min="10" max="1000" oninput="imagePercentBarChange(this.value)" style="width:100%;"><br>
          （100%で幅ピッタリ）<br>
        </p>
        <h3>画像の注釈</h3>
        <p>
          <b class="small">作者名や権利表示、スポイラーの理由など：</b><br>
          @{[ input 'editingImageCopyright','text ','wordsPreView','placeholder="(C)画像の作者名" style="width:70%;"' ]}<br>
        </p>
        <p>
          <b>URL（作者のWebサイトなど）：</b><br>
          @{[ input 'editingImageCopyrightURL','url ','wordsPreView','placeholder="https://..." style="width:90%;"' ]}<br>
        </p>
        <h3>画像に重ねるセリフ</h3>
        <p>
          <textarea name="editingWords" style="width:100%;height:3.6em;" onchange="wordsPreView();" placeholder="「任意の台詞」">$::pc{words}</textarea>
        </p>
        <p>
          <b>セリフの配置</b>：
          <select name="editingWordsX" oninput="wordsPreView();">@{[ option 'editingWordsX','右','左' ]}</select>
          <select name="editingWordsY" oninput="wordsPreView();">@{[ option 'editingWordsY','上','下' ]}</select>
        </p>
      </div>
      <div class="image-custom-form close-button">
        <a class="button" onclick="imagePositionClose()">画像とセリフの設定を閉じる</a>
      </div>
      @{[
        join '', map {
          my $n = $_;
          input("imageFit$n",'hidden')
          . input("imagePercent$n",'hidden')
          . input("imagePositionX$n",'hidden')
          . input("imagePositionY$n",'hidden')
          . input("imageCopyright$n",'hidden')
          . input("imageCopyrightURL$n",'hidden')
          . input("words$n",'hidden')
          . input("wordsX$n",'hidden')
          . input("wordsY$n",'hidden')
        } map { imageSuffix($_) } @imageSlots
      ]}
    </div>
  HTML
}

### チャットパレット --------------------------------------------------
sub renderChatPaletteForm {
  my $palette;
  my %opt = (
    tool => [
      '=>ゆとチャadv.',
      'tekey=>Tekey',
      'bcdice=>その他(BCDice使用)',
    ],
    buff => 1,
    @_,
  );
  if (defined &setupPaletteData) { setupPaletteData(); }
  $palette .= "$_\n" foreach(paletteProperties('',$type));
  my $manualPaletteChange = $set::game eq 'sw2' ? ' onchange="setChatPalette()"' : '';

  $::pc{unitStatusNum} ||= 3;
  my $status;
  foreach ('TMPL',1..$::pc{unitStatusNum}) {
    $status .= '<tr id="unit-status'.$_.'">';
    $status .= '<td class="handle">';
    $status .= '<td>'.input("unitStatus${_}Label",'','','placeholder="ラベル"');
    $status .= '<td>'.input("unitStatus${_}Value",'','','placeholder="値"');
    $status = '<template id="unit-status-template">'.$status.'</template>' if $_ eq 'TMPL';
  }

  return <<~"HTML";
    <section id="section-palette" style="display:none;">
      <div class="box" id="unit-setting">
        <h2>ユニット(コマ)の設定</h2>
        <div class="annotate">各オンラインセッションツールに出力するユニット(コマ)に反映されます。</div>
        <dl>
          <dt>表示名
          <dd>@{[ input 'namePlate','','changeNamePlate','placeholder="ニックネーム、ファーストネームなど"' ]} <small>※コマ出力時、こちらの入力が名前として優先されます。名前が長いキャラなどに</small>
          <dt>発言者色
          <dd>@{[ input 'nameColor','','changeNamePlate' ]} <small>※#から始まる6桁のカラーコードで記入してください。</small>
            <div id="name-plate-view">表示例：
              <span class="ytcha"></span> ／
              <span class="tekey"></span> ／
              <span class="ccfol"></span> ／
              <span class="udona"></span>
            </div>
          <dt>ステータス<br>
          <dd>
            @{[ input 'unitStatusNotOutput','hidden' ]}
            @{[ input 'unitStatusNum','hidden' ]}
            <table id="unit-status">
              <tbody id="unit-status-default" class="highlight-hovered-row">
              <tbody id="unit-status-optional">$status
              <tfoot><tr><td colspan="3" class="add-del-button"><a onclick="addUnitStatus()">▼</a><a onclick="delUnitStatus()">▲</a></div>
            </table>
            <ul class="annotate">
              <li>デフォルトのステータス出力の他に、任意で項目を追加できます。<br>
                また、使わないステータスを出力しないことも選択できます。
              <li>最大値が必要な場合は <code>100/100</code> のように記入してください。
              <li>ツールによっては値に数値しか許容されないため、注意してください。
            </ul>
        </dl>
      </div>
      <div class="box-union">
        <div class="box" id="chatpalette">
          <h2>チャットパレット</h2>
          <div class="annotate">
            ユニット(コマ)のチャットパレットに、ここで設定・入力した内容が自動的に反映されます。<br>
            何も設定しない場合、デフォルト設定のプリセットの内容が反映されます。
          </div>
          <p>
            手動パレットの配置:<select name="paletteInsertType" style="width: auto;"$manualPaletteChange>
              <option value="exchange" @{[ $::pc{paletteInsertType} eq 'exchange'?'selected':'' ]}>プリセットと入れ替える</option>
              <option value="begin"    @{[ $::pc{paletteInsertType} eq 'begin'   ?'selected':'' ]}>プリセットの手前に挿入</option>
              <option value="end"      @{[ $::pc{paletteInsertType} eq 'end'     ?'selected':'' ]}>プリセットの直後に挿入</option>
            </select>
          </p>
          <textarea name="chatPalette" style="--textarea-base-height:6em;" class="autosize" $manualPaletteChange placeholder="例）&#13;&#10;2d6+{冒険者}+{器用}&#13;&#10;&#13;&#10;※入力がない場合、プリセットが自動的に反映されます。">$::pc{chatPalette}</textarea>

          <div class="palette-column">
          <h2>デフォルト変数 （自動的に末尾に出力されます）</h2>
          <textarea id="paletteDefaultProperties" readonly style="height:20em">$palette</textarea>
            <p>
              @{[ checkbox 'chatPalettePropertiesAll','全てのデフォルト変数を出力する','setChatPalette' ]} <br>
              <small>※デフォルトだと、未使用の変数は出力されません</small>
            </p>
          </div>
          <div class="palette-column">
            <h2>プリセット （見本またはコピーペースト用）</h2>
            <textarea id="palettePreset" readonly style="height:20em"></textarea>
            <p>
              @{[ checkbox 'paletteUseVar','デフォルト変数を使う','setChatPalette' ]}
              @{[ $opt{buff} ? checkbox('paletteUseBuff','バフデバフ用変数を使う','setChatPalette') : '' ]}<br>
              @{[ checkbox 'paletteRemoveTags','ルビなどテキスト装飾の構文を取り除く','setChatPalette' ]}
            </p>
            <dl>
              <dt>使用するオンセツール
              <dd class="left">
                @{[ radios 'paletteTool','setChatPalette',@{$opt{tool}} ]}<br>
                <small>※プリセットの内容がツールに合わせたものに切り替わります。<br>　なお、コマ出力の際にはここでの変更に関わらず、自動的に出力先のツールに合わせたものになります。</small>
            </dl>
          </div>
        </div>
        @{[ renderChatPaletteFormOptional() ]}
        <div class="box" id="chatpalette-description">
          <h2>チャットパレットとは？</h2>
          <p>
            「チャットパレット」は、現行の多くのオンラインセッションツールに搭載されている、特定のメッセージやコマンドを簡単に入力できるようにするための機能です。<br>
            　セッション中に頻繁に使用するテキストやダイスコマンド、スキルの使用やキャラクターの行動宣言などを事前に登録しておき、クリック／ダブルクリックで即座にチャット欄に呼び出す／送信することができます。<br>
          </p>
          <p>
            　UIや細かな挙動はツールごとに異なりますが、行単位で区切られるのと、<code>//変数名=値</code><code>{変数名}</code>の記述を用いる変数機能があることは共通しています。<br>
          </p>
        </div>
      </div>
    </section>
  HTML
  sub renderChatPaletteFormOptional {}
}


### シート装飾欄 --------------------------------------------------
sub renderDecorationForm {
  return <<~"HTML";
    <section id="section-color" style="display:none;">
      <h2>シートの装飾設定</h2>
      <div class="box-union">
        <div class="box color-custom">
          <h2>メインカラー</h2>
          <table>
          <tr class="color-range-H"><th>色相</th><td><input type="range" name="colorHeadBgH" min="0" max="360" value="$::pc{colorHeadBgH}" oninput="changeColor();"></td><td id="colorHeadBgHValue">$::pc{colorHeadBgH}</td></tr>
          <tr class="color-range-S"><th>彩度</th><td><input type="range" name="colorHeadBgS" min="0" max="100" value="$::pc{colorHeadBgS}" oninput="changeColor();"></td><td id="colorHeadBgSValue">$::pc{colorHeadBgS}</td></tr>
          <tr class="color-range-L"><th>輝度</th><td><input type="range" name="colorHeadBgL" min="0" max="100" value="$::pc{colorHeadBgL}" oninput="changeColor();"></td><td id="colorHeadBgLValue">$::pc{colorHeadBgL}</td></tr>
          </table>
        </div>
        <div class="box color-custom">
          <h2>サブカラー</h2>
          <table>
          <tr class="color-range-H"><th>色相</th><td><input type="range" name="colorBaseBgH"  min="0" max="360" value="$::pc{colorBaseBgH}" oninput="changeColor();"></td><td id="colorBaseBgHValue">$::pc{colorBaseBgH}</td></tr>
          <tr class="color-range-S"><th>色の濃さ</th><td><input type="range" name="colorBaseBgS"  min="0" max="100" value="$::pc{colorBaseBgS}" oninput="changeColor();"></td><td id="colorBaseBgSValue">$::pc{colorBaseBgS}</td></tr>
          </table>
          <hr>
          <p class="right"><span class="button" onclick="setDefaultColor();">デフォルトに戻す</span></p>
        </div>
        <div class="box font-custom">
          <h2>名称欄のフォント</h2>
          <fieldset>
            <label class="check-button"><input type="radio" name="nameFont" value=""@{[ $::pc{nameFont} eq '' ? ' checked':''] } oninput="changeNameFont()"><span>フォント：<small>デフォルト</small></span></label>
            @{[ renderFontCustomForm() ]}
          </fieldset>
        </div>
      </div>
      <div class="color-sample">
        <div class="light color-set">
          <div class="name">色見本</div>
          <div class="box">
            <table class="data-table">
              <thead><tr><th>データ表組み</th><th>項目1</th><th>項目2</th></tr></thead>
              <tbody>
                <tr><td>ＡＡＡ</td><td>+1</td><td>+0</td></tr>
                <tr><td>ＢＢＢ</td><td>+2</td><td>+0</td></tr>
              </tbody>
            </table>
          </div>
          <div class="box">
            <h2>大見出し</h2>
            <h3>中見出し</h3>
            <h4>小見出し</h4>
            <table class="note-table">
              <thead><tr><th>テーブルヘッダ</th><td></td></tr></thead>
              <tbody><tr><th>テーブル見出し</th><td>テーブルセル</td></tr></tbody>
            </table>
            <p>
              <a class="link">未読リンク</a> <a class="visited">既読リンク</a>
            </p>
          </div>
        </div>
        <div class="night">
          <div class="name color-set">色見本</div>
          <div class="box color-set">
            <table class="data-table">
              <thead><tr><th>データ表組み</th><th>項目1</th><th>項目2</th></tr></thead>
              <tbody>
                <tr><td>ＡＡＡ</td><td>+1</td><td>+0</td></tr>
                <tr><td>ＢＢＢ</td><td>+2</td><td>+0</td></tr>
              </tbody>
            </table>
          </div>
          <div class="box color-set">
            <h2>大見出し</h2>
            <h3>中見出し</h3>
            <h4>小見出し</h4>
            <table class="note-table">
              <thead><tr><th>テーブルヘッダ</th><td></td></tr></thead>
              <tbody><tr><th>テーブル見出し</th><td>テーブルセル</td></tr></tbody>
            </table>
            <p>
              <a class="link">未読リンク</a> <a class="visited">既読リンク</a>
            </p>
          </div>
        </div>
      </div>
    </section>
  HTML
}
## フォントカスタム欄
sub renderFontCustomForm {
  my $html;
  my $i = 1;
  foreach (@set::googlefonts) {
    $html .= '<label class="check-button"><input type="radio" name="nameFont" value="'.$_->[0].'"'.($::pc{nameFont} eq $_->[0] ? ' checked':'').' oninput="changeNameFont()"><span style="font-family:'."'$_->[0]'".';font-weight:'.$_->[1].';">フォント：<small>'.$_->[0].'</small></span></label>';
    $i++;
  }
  return $html.'<script>const fontList = '.JSON::PP->new->encode(\@set::googlefonts).';</script>';
}

### 削除フォーム --------------------------------------------------
sub renderDeleteForm {
  return if ($mode ne 'edit');

  my $html = <<~"HTML";
    <form name="del" method="post" action="./" class="deleteform">
      <fieldset style="font-size: 80%;">
        <input type="hidden" name="mode" value="delete">
        <input type="hidden" name="type" value="$::pc{type}">
        <input type="hidden" name="id"   value="$::in{id}">
        <input type="hidden" name="pass" value="$::in{pass}">
        <input type="checkbox" name="check1" value="1" required>
        <input type="checkbox" name="check2" value="1" required>
        <input type="checkbox" name="check3" value="1" required>
        <input type="submit" value="シート削除"><br>
        ※チェックを全て入れてください
      </fieldset>
    </form>
  HTML
  # 管理者用画像削除フォーム
  if(isMasterAccount($LOGIN_ID)){
    $html .= <<~"HTML";
      <form name="imgdel" method="post" action="./" class="deleteform">
        <fieldset style="font-size: 80%;">
          <input type="hidden" name="mode" value="img-delete">
          <input type="hidden" name="type" value="$::pc{type}">
          <input type="hidden" name="id"   value="$::in{id}">
          <input type="hidden" name="pass" value="$::in{pass}">
          <input type="checkbox" name="check1" value="1" required>
          <input type="checkbox" name="check2" value="1" required>
          <input type="checkbox" name="check3" value="1" required>
          <input type="submit" value="画像削除">
        </fieldset>
      </form>
      <p class="right">@{[ ($::in{log} || $::in{overwrite})?$::in{log}:'最終' ]}更新時のIP:$::pc{IP}</p>
    HTML
  }
  return $html;
}

1;
