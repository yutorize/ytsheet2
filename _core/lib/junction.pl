################## 各処理へ移動 ##################
use strict;
#use warnings;
use utf8;
use Encode;
use FindBin;

our $ver = "2.01.023";

# セッション一覧の検索結果はこのリクエスト内だけで共有する。
local $::loginSessionCache;

our %in;
for (param()){ $in{$_} = param($_); }

my $mode = $in{mode};
$ENV{HTML_TEMPLATE_ROOT} = $FindBin::Bin;

if($mode eq 'reset' || $mode eq 'supporter'){
  print "Cache-Control: no-store\n";
  print "Referrer-Policy: no-referrer\n";
}

if($mode =~ /\A(?:passchange|reminder|reset|delete-account)\z/ && !passwordLoginEnabled()){
  error('403:パスワードログインは無効です。');
}

#if ( $mode eq 'register'
#  || $mode eq 'option'
#  || $mode eq 'passchange'
#  || $mode eq 'reset'
#){
#  error('ユーザーID関連機能メンテナンス中：2025// :～');
#}
#if ( $mode eq 'make'
#  || $mode eq 'save'
#  || $mode eq 'bu-naming'
#  || $mode eq 'delete'
#  || $mode eq 'image-delete'
#){
#  error('データ保存機能関連メンテナンス中：2026/10/12 3:42～終了未定（数十分間予定）');
#}

if($mode eq 'register'){
  my $submitting = defined $in{id} || ($ENV{REQUEST_METHOD} // '') eq 'POST';
  if(!passwordLoginEnabled() && ($submitting || !enabledOAuthProviders())){
    error('403:パスワードログインは無効です。');
  }
  if($submitting){
    require $set::lib_register;                    #登録処理
  }
  else {
    require $set::lib_form;                        #新規登録フォーム
  }
}
elsif($mode eq 'option'){
  if($in{name})  { require $set::lib_register; }    #オプション変更処理
  else           { require $set::lib_form; }        #オプションフォーム
}
elsif($mode eq 'supporter'){
  error('401:支援者キーを登録するにはログインが必要です。') unless check();
  error('403:支援者キーの登録は無効です。') unless %set::supporterKeys;
  if(($ENV{REQUEST_METHOD} // '') eq 'POST'){ require $set::lib_register; }
  else { require $set::lib_form; }
}
elsif($mode eq 'passchange'){
  require $set::lib_register;    #パスワード変更処理
}
elsif($mode eq 'login')   {
  if($in{id}) { &logIn($in{id},$in{password}); }  #ログイン
  else        { require $set::lib_form; }          #ログインフォーム
}
elsif($mode eq 'reminder')   {
  if($in{mail}) { require $set::lib_reminder; }  #IDリマインダ
  elsif($in{id}){ require $set::lib_reminder; }  #メール送信
  else          { require $set::lib_form; }      #リマインダフォーム
}
elsif($mode eq 'reset')   {
  if($in{password}) { require $set::lib_reminder; }  #パスリセット処理
  else              { require $set::lib_form; }  #パスリセットフォーム
}
elsif($mode eq 'making')   {
  if($in{make})     { require $set::lib_making; }  #キャラクター作成
  else              { require $set::lib_list_make; }  #キャラクター作成フォーム
}
elsif($mode eq 'delete-account')   {
  require $set::lib_register;
}
elsif($mode eq 'logout')     { &logOut; }   #ログアウト
elsif($mode eq 'option')     { require $set::lib_form; }   #オプション
elsif($mode eq 'blanksheet') { require $set::lib_edit; }   #ブランクシート
elsif($mode eq 'edit')       { require $set::lib_edit; }   #編集
elsif($mode eq 'copy')       { require $set::lib_edit; }   #コピー
elsif($mode eq 'convert')    { require $set::lib_edit; }   #コンバート編集
elsif($mode eq 'edit-help')  { require $set::lib_form; }   #編集
elsif($mode eq 'convertform'){ require $set::lib_form; }   #コンバートフォーム
elsif($mode eq 'make')       { require $set::lib_save; }   #新規作成
elsif($mode eq 'save')       { require $set::lib_save; }   #更新
elsif($mode eq 'migrate-enemy' && $set::game eq 'dx3') {
  require $::core_dir . '/lib/dx3/migrate-enemy.pl';
  migrateEnemyRequest();
}
elsif($mode eq 'bu-naming')  { require $set::lib_others; } #過去ログ命名
elsif($mode eq 'delete')     { require $set::lib_delete; } #削除
elsif($mode eq 'img-delete') { require $set::lib_delete; } #画像削除
elsif($mode eq 'palette')    { require $set::lib_palette; }#チャットパレット表示
elsif($mode eq 'js-consts')  { &printJS('consts') }        #JS用定数
elsif($mode eq 'image')      { require $set::lib_others; }#画像表示
elsif($mode eq 'ogp-image')  { require $set::lib_others; }#画像表示
elsif(($in{id}||$in{url}) && $mode eq 'json') { require $set::lib_json; }#外部アプリ連携
elsif($mode eq 'admin-id-check') { require $set::lib_admin_id_check; } #管理者用ID重複チェック
elsif($in{id})  { require $set::lib_view; }   #シート表示
elsif($in{url}) { require $set::lib_view; }   #シート表示（コンバート）
else {
  changeFileByType($in{type});
  require $set::lib_list_char;
}   #一覧表示

1;
