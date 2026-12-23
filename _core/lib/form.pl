################## フォーム ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";
use HTML::Template;

my $mode = $::in{mode};
my $session = getLoginSession();
my $LOGIN_ID = $session ? $session->{id} : 0;
if($LOGIN_ID && $mode =~ /register|login/){ print "Location: ./\n\n"; exit; }

my $token = randomId(12);

if($mode eq 'register'){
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
$INDEX->param(modeOption   => 1) if $mode =~ /\A(?:option|passchange|passadd)\z/;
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

if($session && $mode =~ /\A(?:option|passchange|passadd)\z/){
  my (undef, $hash, $name, $mail, undef, $source, $stored) = getLoginAccount($LOGIN_ID);
  my $password_account = passwordLoginEnabled() && userHasPassword($hash, $source);
  my $password_available = passwordLoginEnabled() && !$password_account;
  my $recent = isRecentLogin($session);
  my $identities = accountOAuthIdentities($LOGIN_ID, $source, $stored);
  my $link_token = isRecentLogin($session, $set::oauth_link_max_age)
    ? accountActionToken($session, 'oauth-link') : '';
  my @providers = map {
    my $can_unlink = canUnlinkOAuthProvider($_, $identities, $password_account, $session->{method});
    +{
      service => $_, linked => exists $identities->{$_}, linkToken => $link_token,
      canUnlink => $can_unlink,
      unlinkToken => $recent && $can_unlink ? accountActionToken($session, "oauth-unlink:$_") : '',
    }
  } grep { exists $identities->{$_} || oauthProviderConfig($_) } qw(Google Discord X);

  $INDEX->param(setMessage => $main::set_message);
  $INDEX->param(userName => $name, userMail => $mail);
  $INDEX->param(accountToken => accountActionToken($session, 'account-info'));
  $INDEX->param(ACCOUNT_PROVIDERS => \@providers);
  $INDEX->param(LOGIN_METHODS => $password_available || @providers > 0);
  $INDEX->param(ADD_PASSWORD => $password_available && $recent);
  $INDEX->param(REAUTH_TO_LINK => !$link_token && scalar grep { !$_->{linked} } @providers);
  $INDEX->param(REAUTH_FOR_LOGIN_METHODS => !$recent && ($password_available || scalar grep { $_->{canUnlink} } @providers));
  $INDEX->param(PASSWORD_ACCOUNT => $password_account);
  if ($password_available && $recent) {
    $INDEX->param(passAddToken => accountActionToken($session, 'passadd'));
  }
  if ($password_account) {
    $INDEX->param(passChangeToken => accountActionToken($session, 'passchange'));
    $INDEX->param(deleteToken => accountActionToken($session, 'delete-account'));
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
setLoginTemplate($INDEX);

$INDEX->param(token => $token);
$INDEX->param(registerkey => 1) if $set::registerkey;

$INDEX->param(title => $set::title);
$INDEX->param(ver => $main::ver);
$INDEX->param(coreDir => $::core_dir);
$INDEX->param(gameDir => $set::game);
$INDEX->param(systemId => $set::system_id || $set::game);

### 出力 #############################################################################################
print "Cache-Control: no-store\n" if $mode =~ /\A(?:option|passchange|passadd)\z/;
print "Content-Type: text/html\n\n";
print outputTemplate($INDEX);

1;
