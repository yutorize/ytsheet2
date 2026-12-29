################## インフォメーション ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";
use HTML::Template;

my $LOGIN_ID = check;

### テンプレート読み込み #############################################################################
my $INDEX = HTML::Template->new( filename => $set::skin_tmpl, utf8 => 1,
  path => ['./', $::core_dir],
  die_on_bad_params => 0, die_on_missing_include => 0, case_sensitive => 1);

$INDEX->param(modeInfo => 1);

$INDEX->param(LOGIN_ID => $LOGIN_ID);
setLoginTemplate($INDEX);

my $code;
my $message = $main::message =~ s/^([0-9]{3}):/$code = $1; ''/er;
if ($::in{mode} eq 'supporter' && $code eq '401') {
  $message .= <<~'HTML';
    <br><a href="./?mode=login" target="_blank" rel="noopener noreferrer">ログインページを開く（新しいタブ）</a>
    <br>ログイン後、このタブに戻って<a href="./?mode=supporter">支援者キーの登録ページを開いてください</a>。
    HTML
}
$INDEX->param(message => $message);
$INDEX->param(header => $main::header . ($::statusCode{$code} ? qq|<span class="small"> - $::statusCode{$code}</span>| : ""));
$INDEX->param(isError => $code || 200) if $::isError;

$INDEX->param(title => $set::title);
$INDEX->param(ver => $main::ver);
$INDEX->param(coreDir => $main::core_dir);
$INDEX->param(gameDir => $set::game);
$INDEX->param(systemId => $set::system_id || $set::game);
$INDEX->param(noindex => 1);

### 出力 #############################################################################################
if($code){
  if($::statusCode{$code}){ print "Status: $::statusCode{$code}\n"; }
  else { print "Status: $code\n"; }
}
print "Content-Type: text/html; charset=utf-8\n\n";
print outputSkinTemplate($INDEX);

1;
