################## フォーム ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";
use HTML::Template;

my $mode = $::in{mode};
my $session = getLoginSession();
my $LOGIN_ID = $session ? $session->{id} : 0;
if($session && ($mode eq 'register' || $mode eq 'login')){ print "Location: ./\n\n"; exit; }

my $token = randomId(12);

if($mode eq 'register' && passwordLoginEnabled()){
  storeToken($token, time + 86400);
}
if($mode eq 'reset'){
  $token = $::in{code};
}

### テンプレート読み込み #############################################################################
my $INDEX = HTML::Template->new( filename => $set::skin_tmpl, utf8 => 1,
  path => ['./', $::core_dir."/skin/_common", $::core_dir],
  die_on_bad_params => 0, die_on_missing_include => 0, case_sensitive => 1);

$INDEX->param(modeRegister => 1) if $mode eq 'register';
$INDEX->param(modeOAuthRegister => 1) if $mode eq 'oauth-register';
$INDEX->param(modeLogin    => 1) if $mode eq 'login';
$INDEX->param(modeReminder => 1) if $mode eq 'reminder';
$INDEX->param(modeReset    => 1) if $mode eq 'reset';
$INDEX->param(modeOption   => 1) if $mode eq 'option';
$INDEX->param(modeConvert  => 1) if $mode eq 'convertform';

if($mode eq 'reminder'){
  $INDEX->param(PASSWORD_RESET_AVAILABLE => defined passwordResetUrl());
}

if($mode eq 'register' || $mode eq 'oauth-register'){
  $INDEX->param(registrationIdRules());
}
if($mode eq 'oauth-register'){
  $INDEX->param(%{$main::oauth_registration});
}

if($session && $mode eq 'supporter'){
  $INDEX->param(
    modeSupporter => 1,
    pageTitle => '支援者キーの登録 - ',
    noindex => 1,
    supporterToken => accountActionToken($session, 'supporter'),
    supporterMessage => $::supporterMessage,
    supporterRegistered => length($session->{supporterId}) ? 1 : 0,
  );
}
elsif($session && $mode eq 'option'){
  my (undef, $hash, $name, $mail, undef, $source, $stored) = getLoginAccount($LOGIN_ID);
  my $password_account = passwordLoginEnabled() && userHasPassword($hash, $source);
  my $identities = accountOAuthIdentities($source, $stored);
  my $link_token = accountActionToken($session, 'oauth-link');
  my @providers = map {
    my $remaining = oauthUnlinkRemainingMethod($_, $identities, $password_account, $session->{method});
    +{
      oauthProviderTemplateParams($_),
      linked => exists $identities->{$_}, linkToken => $link_token,
      unlinkToken => $remaining ? accountActionToken($session, "oauth-unlink:$_") : '',
      unlinkRequiresPassword => ($remaining // '') eq 'password',
    }
  } grep { exists $identities->{$_} || oauthProviderConfig($_) } qw(Google Discord X);

  $INDEX->param(setMessage => $main::set_message);
  $INDEX->param(userName => $name, userMail => $mail);
  $INDEX->param(accountToken => accountActionToken($session, 'account-info'));
  $INDEX->param(ACCOUNT_PROVIDERS => \@providers);
  $INDEX->param(CAN_UNLINK_OAUTH => scalar grep { $_->{unlinkToken} } @providers);
  $INDEX->param(PASSWORD_ACCOUNT => $password_account);
  if ($password_account) {
    $INDEX->param(passChangeToken => accountActionToken($session, 'passchange'));
    $INDEX->param(deleteToken => accountActionToken($session, 'delete-account'));
  }
  else {
    my @delete_providers = grep { $_->{linked} && oauthProviderConfig($_->{service}) } @providers;
    if (@delete_providers) {
      $INDEX->param(DELETE_OAUTH_PROVIDERS => \@delete_providers);
      $INDEX->param(deleteToken => accountActionToken($session, 'oauth-delete-account'));
    }
  }
}
elsif($mode eq 'convertform'){
  my @urls;
  foreach (keys %set::convert_url){
    push(@urls, { URL => $_ });
  }
  $INDEX->param(ConvertURLs => \@urls);
}
elsif($mode eq 'edit-help'){
  $INDEX->param(pageTitle => 'テキスト装飾・整形ルール - ');
  $INDEX->param(textRule => renderTextRule());
}

$INDEX->param(LOGIN_ID => $LOGIN_ID);
setLoginTemplate($INDEX, $mode eq 'register');

$INDEX->param(token => $token);
$INDEX->param(registerkey => 1) if registrationKeyRequired();

$INDEX->param(title => $set::title);
$INDEX->param(ver => $main::ver);
$INDEX->param(coreDir => $::core_dir);
$INDEX->param(gameDir => $set::game);
$INDEX->param(systemId => $set::system_id || $set::game);

### 出力 #############################################################################################
print "Cache-Control: no-store\n" if $mode eq 'option';
print "Content-Type: text/html\n\n";
print outputSkinTemplate($INDEX);

1;
