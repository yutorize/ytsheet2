use strict;
use utf8;
use open ':utf8';
use CGI qw(param request_method redirect);
use Digest::SHA qw(sha256 sha256_hex);
use Fcntl qw(O_WRONLY O_CREAT O_EXCL LOCK_SH);
use HTTP::Request::Common qw(POST GET);
use JSON::PP qw(decode_json encode_json);
use LWP::UserAgent;
use MIME::Base64 qw(encode_base64 encode_base64url decode_base64url);
use URI;
use URI::Escape qw(uri_escape);
use URI::QueryParam;

my %services = (
  Google => {
    authorize => 'https://accounts.google.com/o/oauth2/v2/auth',
    token => 'https://oauth2.googleapis.com/token',
    profile => 'https://www.googleapis.com/oauth2/v1/userinfo',
    scope => 'https://www.googleapis.com/auth/userinfo.profile https://www.googleapis.com/auth/userinfo.email',
  },
  Discord => {
    authorize => 'https://discord.com/oauth2/authorize',
    token => 'https://discord.com/api/oauth2/token',
    profile => 'https://discord.com/api/users/@me',
    scope => 'identify email',
  },
  X => {
    authorize => 'https://x.com/i/oauth2/authorize',
    token => 'https://api.x.com/2/oauth2/token',
    profile => 'https://api.x.com/2/users/me',
    scope => 'tweet.read users.read',
  },
);

my $browser = LWP::UserAgent->new(
  agent => 'ytsheet2 OAuth',
  requests_redirectable => [],
  timeout => 15,
);

sub runOAuthLogin {
  binmode STDOUT, ':utf8';
  print "Cache-Control: no-store\n";
  my $method = request_method();
  my $mode = scalar param('mode') // '';
  if ($mode eq 'register' && ($method eq 'GET' || $method eq 'POST')) {
    registerOAuthAccount($method);
    return;
  }
  my $provider = scalar param('provider') // '';
  my ($session, $purpose, $action) = (undef, '', '');
  if ($method eq 'POST' && $mode eq 'link') {
    $session = requireAccountAction(scalar param('_token'), 'oauth-link');
    $purpose = $action = 'link';
  }
  elsif ($method eq 'POST' && $mode eq 'unlink') {
    $session = requireAccountAction(scalar param('_token'), "oauth-unlink:$provider");
    $purpose = 'unlink';
    $action = prepareOAuthUnlink($provider, $session, scalar param('password'));
  }
  elsif ($method eq 'POST' && $mode eq 'delete-account') {
    $session = requireAccountAction(scalar param('_token'), 'oauth-delete-account');
    my @account = getLoginAccount($session->{id});
    error('401:ログインし直してください。')
      if !@account || $account[1] eq 'DELETED' || ($account[7] // '') ne $session->{generation};
    my $error = oauthAccountDeletionError(\@account, $provider);
    error($error) if $error;
    $purpose = $action = 'delete';
  }
  elsif ($method ne 'GET' || $mode eq 'unlink' || $mode eq 'delete-account') {
    error('400:ログインリクエストが無効です。');
  }

  if (!$session) {
    my $state = scalar param('state');
    if (defined $state || defined scalar param('code') || defined scalar param('error')) {
      finishOAuthLogin($state // '');
      return;
    }
  }

  my $config = oauthProviderConfig($provider) or error('400:指定されたログイン方法は利用できません。');
  my $service = $services{$provider};
  my $state = join('-', grep { length } ($provider, $action, secureRandomHex(32)));
  my $verifier = $provider eq 'X' ? secureRandomHex(32) : '';

  my $url = URI->new($service->{authorize});
  if ($config->{login_url}) {
    # 旧設定の追加オプションを引き継ぐ。認証に使う値は設定から組み立てる。
    $url->query(URI->new($config->{login_url})->query);
  }
  my $scope = $config->{scope} || $service->{scope};
  $scope =~ tr/+/ /;
  if ($provider eq 'Discord') {
    my @scopes = grep { $_ ne 'guilds' } split ' ', $scope;
    push @scopes, 'guilds' if @set::oauth_discord_login_servers && (!$purpose || $purpose eq 'link');
    $scope = join ' ', @scopes;
  }
  $url->query_param(response_type => 'code');
  $url->query_param(client_id => $config->{client_id});
  $url->query_param(redirect_uri => $config->{redirect_url});
  $url->query_param(scope => $scope);
  $url->query_param(state => $state);
  $url->query_param(prompt => 'select_account') if $session && $provider eq 'Google';
  $url->query_param(prompt => 'consent') if $session && $provider eq 'Discord';
  if ($verifier) {
    $url->query_param(code_challenge => encode_base64url(sha256($verifier)));
    $url->query_param(code_challenge_method => 'S256');
  }

  my $deadline = time + 600;
  my $binding_scope = $purpose eq 'link' ? $state : "$state:$deadline";
  my $binding = $session ? accountActionToken($session, $binding_scope) : '';
  my $cookie = oauthCookie($provider, $config, join('.', $state, $verifier, $deadline, $binding), '+10m', $purpose);
  print redirect(-uri => $url->as_string, -cookie => $cookie);
}

sub finishOAuthLogin {
  my ($state) = @_;
  my ($provider, $action) = $state =~ /\A(Google|Discord|X)-(?:(link|unlink(?:-password)?|delete)-)?[0-9a-f]{64}\z/;
  my $config = $provider && oauthProviderConfig($provider);
  error('400:ログインの有効期限が切れたか、リクエストが無効です。') unless $config;

  $action //= '';
  my $unlink = $action =~ /\Aunlink/;
  my $purpose = $unlink ? 'unlink' : $action;
  my $expired_cookie = oauthCookie($provider, $config, '', '-1d', $purpose);
  my %cookies = CGI::Cookie->fetch;
  my $cookie = $cookies{$expired_cookie->name};
  my ($expected_state, $verifier, $deadline, $binding) = split /\./, ($cookie ? scalar $cookie->value : '');
  if ($state ne ($expected_state // '') || !defined $deadline || $deadline !~ /\A[0-9]+\z/ || $deadline < time
    || ($provider eq 'X' && $verifier !~ /\A[0-9a-f]{64}\z/)) {
    error('400:ログインの有効期限が切れたか、リクエストが無効です。');
  }
  print "Set-Cookie: $expired_cookie\n";
  my $binding_scope = $purpose eq 'link' ? $state : "$state:$deadline";
  checkOAuthActionSession($binding_scope, $binding) if $purpose;

  my $code = scalar param('code');
  error('400:ログインを完了できませんでした。') if defined scalar param('error') || !defined $code || $code eq '';

  my $service = $services{$provider};
  my %form = (
    grant_type => 'authorization_code',
    code => $code,
    redirect_uri => $config->{redirect_url},
  );
  my $request;
  if ($provider eq 'X') {
    $form{code_verifier} = $verifier;
    $request = POST $service->{token}, \%form;
    my $credentials = join(':', map { uri_escape($_) } @$config{qw(client_id client_secret)});
    $request->header(Authorization => 'Basic '.encode_base64($credentials, ''));
  }
  else {
    $form{client_id} = $config->{client_id};
    $form{client_secret} = $config->{client_secret};
    $request = POST $service->{token}, \%form;
  }

  my $token = oauthResponse($request);
  my $access_token = ref($token) eq 'HASH' ? $token->{access_token} : undef;
  error('401:ログインに失敗しました。やり直してください。')
    unless defined $access_token && !ref($access_token) && $access_token =~ /\A[A-Za-z0-9._~+\/=\-]+\z/;

  my $profile = oauthResponse(GET $service->{profile}, Authorization => "Bearer $access_token");
  $profile = $profile->{data} if $provider eq 'X' && ref($profile) eq 'HASH';
  error('401:外部サービスのユーザー情報を取得できませんでした。')
    unless ref($profile) eq 'HASH' && !ref($profile->{id}) && ($profile->{id} // '') =~ /\A[0-9]{1,64}\z/;

  my $verified_guild = '';
  if ($provider eq 'Discord' && @set::oauth_discord_login_servers && (!$purpose || $purpose eq 'link')) {
    my $guilds = oauthResponse(GET 'https://discord.com/api/users/@me/guilds', Authorization => "Bearer $access_token");
    my %allowed = map { $_ => 1 } @set::oauth_discord_login_servers;
    my ($guild) = ref($guilds) eq 'ARRAY'
      ? grep { ref($_) eq 'HASH' && ($_->{id} // '') =~ /\A[0-9]+\z/ && $allowed{$_->{id}} } @$guilds
      : ();
    error('403:指定されたDiscordサーバーに所属しているユーザーのみ利用できます。')
      unless $guild;
    $verified_guild = $guild->{id};
  }

  if ($purpose) {
    my $session = checkOAuthActionSession($binding_scope, $binding);
    if ($unlink) {
      finishOAuthUnlink($provider, $profile->{id}, $session, $action eq 'unlink-password');
      return;
    }
    if ($purpose eq 'delete') {
      deleteLoginAccount($session, sub { oauthAccountDeletionError($_[0], $provider, $profile->{id}) });
      return;
    }
    oauthUserId($provider, $profile, $session);
    print "Status: 303 See Other\nLocation: ./?mode=option\n\n";
    return;
  }

  my $generation;
  my $id = oauthUserId($provider, $profile, undef, undef, \$generation);
  if (!defined $id) {
    my $ticket = secureRandomHex(32);
    my $details = { id => $profile->{id}, name => $profile->{name} // $profile->{username},
                    email => $profile->{email}, guild => $verified_guild };
    storeToken($ticket, time + 600, oauthRegistrationScope($provider, $config), encode_base64url(encode_json($details)));
    my $cookie = oauthCookie($provider, $config, $ticket, '+10m', 'register');
    print "Status: 303 See Other\nSet-Cookie: $cookie\nLocation: ./oauth.cgi?mode=register&provider=$provider\n\n";
    return;
  }

  my $session = startLoginSession($id, $provider, $verified_guild, undef, $generation);
  print "Status: 302 Found\n${session}Location: ./\n\n";
}

sub checkOAuthActionSession {
  my ($binding_scope, $binding) = @_;
  my $session = getLoginSession();
  error('403:アカウント画面を開き直してから操作してください。')
    unless $session && defined $binding && $binding eq accountActionToken($session, $binding_scope);
  return $session;
}

sub oauthAccountDeletionError {
  my ($account, $provider, $subject) = @_;
  return '403:パスワードを入力してアカウントを削除してください。'
    if passwordLoginEnabled() && userHasPassword($account->[1], $account->[5]);
  my $identities = accountOAuthIdentities(@$account[0, 5, 6]);
  return '403:連携済みの外部サービスを選んでください。' unless exists $identities->{$provider};
  return '403:連携済みの外部アカウントと認証した外部アカウントが一致しません。'
    if defined $subject && $identities->{$provider} ne $subject;
  return;
}

sub prepareOAuthUnlink {
  my ($provider, $session, $password) = @_;
  my @account = getLoginAccount($session->{id});
  error('401:ログインし直してください。')
    if !@account || $account[1] eq 'DELETED' || ($account[7] // '') ne $session->{generation};

  my $identities = accountOAuthIdentities($account[0], $account[5], $account[6]);
  my $password_account = passwordLoginEnabled() && userHasPassword($account[1], $account[5]);
  my $remaining = oauthUnlinkRemainingMethod($provider, $identities, $password_account, $session->{method});
  error('409:解除後に使えるログイン方法が必要です。') unless $remaining;
  return 'unlink' if $remaining eq 'oauth';

  error('401:現在のパスワードが一致しません。') unless verifyCrypt($password, $account[1]);
  return 'unlink-password';
}

sub finishOAuthUnlink {
  my ($provider, $subject, $session, $password_verified) = @_;
  my $id = $session->{id};
  overwriteFile(userFilePathForWrite(), sub {
    my ($READ, $WRITE) = @_;
    my $updated;
    while (my $line = <$READ>) {
      if (index($line, "$id<>") != 0) {
        print $WRITE $line;
        next;
      }
      my @account = split /<>/, $line =~ s/\r?\n\z//r, -1;
      return '401:ログインし直してください。'
        if $updated || $account[1] eq 'DELETED' || ($account[7] // '') ne $session->{generation};
      my $identities = accountOAuthIdentities($id, $account[5], $account[6]);
      return '403:解除する外部アカウントと認証した外部アカウントが一致しません。'
        unless ($identities->{$provider} // '') eq $subject;
      my $password_account = passwordLoginEnabled() && userHasPassword($account[1], $account[5]);
      my $remaining = oauthUnlinkRemainingMethod($provider, $identities, $password_account, $session->{method});
      return '409:解除後に使えるログイン方法が必要です。' unless $remaining;
      return '403:解除後にパスワードだけが残るため、アカウント画面から操作をやり直してください。'
        if $remaining eq 'password' && !$password_verified;
      delete $identities->{$provider};
      setAccountIdentities(\@account, $identities);
      $account[7] = secureRandomHex(16);
      print $WRITE loginAccountLine(\@account) or return '500:ユーザー情報を保存できませんでした。';
      $updated = 1;
    }
    return $updated ? undef : '401:アカウントを確認できませんでした。';
  }, 0600);

  print setCookie($set::cookie, '', '', '-1d');
  info('連携解除完了', '連携を解除しました。残っているログイン方法でログインし直してください。');
}

sub oauthCookie {
  my ($provider, $config, $value, $expires, $purpose) = @_;
  my $secure = (URI->new($config->{redirect_url})->scheme // '') eq 'https';
  my $site = substr sha256_hex($config->{redirect_url}), 0, 16;
  my $name = ($secure ? '__Host-' : '')."${set::cookie}_oauth_${site}_${provider}";
  $name .= "_$purpose" if $purpose;
  return CGI::Cookie->new(
    -name => $name, -value => $value, -expires => $expires, -path => '/',
    -secure => $secure, -httponly => 1, -samesite => 'Lax',
  );
}

sub oauthRegistrationScope {
  my ($provider, $config) = @_;
  return 'oauth-register:'.sha256_hex(join("\0", $provider, $config->{client_id}, $config->{redirect_url}));
}

sub oauthRegistrationProfile {
  my ($ticket, $scope) = @_;
  open my $READ, '<', $set::tokenfile or return;
  flock($READ, LOCK_SH) or error('500:登録情報を確認できませんでした。');
  while (my $line = <$READ>) {
    my ($token, $expires, $purpose, $payload) = split /<>/, $line;
    if ($token eq $ticket && $expires >= time && ($purpose // '') eq $scope && defined $payload) {
      return eval { decode_json(decode_base64url($payload)) };
    }
  }
  return;
}

sub registerOAuthAccount {
  my ($method) = @_;
  my $provider = scalar param('provider') // '';
  my $config = oauthProviderConfig($provider) or error('400:指定されたログイン方法は利用できません。');
  my $expired_cookie = oauthCookie($provider, $config, '', '-1d', 'register');
  my %cookies = CGI::Cookie->fetch;
  my $cookie = $cookies{$expired_cookie->name};
  my $ticket = $cookie ? scalar $cookie->value : '';
  my $scope = oauthRegistrationScope($provider, $config);
  my $profile = $ticket =~ /\A[0-9a-f]{64}\z/ && oauthRegistrationProfile($ticket, $scope);
  error('400:登録の有効期限が切れました。ログイン画面からやり直してください。') unless ref($profile) eq 'HASH';
  if ($provider eq 'Discord' && @set::oauth_discord_login_servers &&
      !grep { $_ eq $profile->{guild} } @set::oauth_discord_login_servers) {
    error('403:指定されたDiscordサーバーに所属しているユーザーのみ利用できます。');
  }

  my $form_token = sha256_hex("oauth-register:$ticket");
  my ($input, $message) = ('', '');
  if ($method eq 'POST') {
    error('403:登録画面を開き直してください。') unless (scalar param('_token') // '') eq $form_token;
    $input = scalar param('id') // '';
    my $key = scalar param('registerkey');
    if ($message = registrationIdError($input)) {
      print "Status: 400 Bad Request\n";
    }
    elsif ($message = registrationKeyError($key)) {
      print "Status: 403 Forbidden\n";
    }
    else {
      my $generation;
      my $id = oauthUserId($provider, $profile, undef, {
        id => $input, registerkey => $key, ticket => $ticket, scope => $scope,
      }, \$generation);
      if (defined $id) {
        my $session = startLoginSession($id, $provider, $profile->{guild}, undef, $generation);
        print "Status: 303 See Other\nSet-Cookie: $expired_cookie\n${session}Location: ./\n\n";
        return;
      }
      $message = 'そのIDは使用されています。別のIDを入力してください。';
      print "Status: 409 Conflict\n";
    }
  }

  my %rules = registrationIdRules();
  local $::in{mode} = 'oauth-register';
  local $main::oauth_registration = {
    oauthProvider => $provider, oauthRegistrationToken => $form_token,
    requestedId => substr($input, 0, $rules{registrationIdMaxLength}), registrationMessage => $message,
  };
  require $set::lib_form;
}

sub oauthResponse {
  my ($request) = @_;
  my $response = $browser->request($request);
  return unless $response->is_success;
  return eval { decode_json($response->content) };
}

sub oauthUserId {
  my ($provider, $profile, $link_session, $registration, $generation) = @_;
  my $link_id = $link_session ? $link_session->{id} : undef;
  my $subject = $profile->{id};
  my $id = $registration ? $registration->{id} : '';
  my ($name, $mail) = ($profile->{name} // $profile->{username}, $profile->{email});
  foreach ($name, $mail) {
    $_ = '' if !defined $_ || ref $_;
    s/[<>\x00-\x1f\x7f]//g;
  }
  $name ||= $id || 'oauth-'.lc($provider)."-$subject";

  my $user_id;
  my $update = sub {
    my ($READ, $WRITE) = @_;
    my @rows;
    my %owner_generations;
    my (@owners, $target_index, @target, $reserved);
    while (my $line = <$READ>) {
      push @rows, $line if defined $link_id;
      my @row = split /<>/, $line =~ s/\r?\n\z//r, -1;
      my ($row_id, $hash, undef, undef, undef, $source, $stored) = @row;
      next unless defined $row_id && defined $hash;
      $reserved = 1 if $registration && $row_id eq $id;
      next if $hash eq 'DELETED';
      my $identities = accountOAuthIdentities($row_id, $source, $stored);
      if (($identities->{$provider} // '') eq $subject) {
        push @owners, $row_id;
        $owner_generations{$row_id} = $row[7] // '';
      }
      if (defined $link_id && $row_id eq $link_id) {
        $target_index = $#rows;
        @target = @row;
      }
    }
    if (defined $link_id) {
      return '401:連携先のアカウントを確認できませんでした。' unless defined $target_index;
      return '401:ログインし直してください。' if ($target[7] // '') ne ($link_session->{generation} // '');
      return '409:この外部アカウントは別のゆとシートアカウントで利用されています。'
        if grep { $_ ne $link_id } @owners;
      my $identities = accountOAuthIdentities($link_id, $target[5], $target[6]);
      return '409:このサービスにはすでに別の外部アカウントが連携されています。'
        if exists $identities->{$provider} && $identities->{$provider} ne $subject;
      $identities->{$provider} = $subject;
      setAccountIdentities(\@target, $identities);
      $rows[$target_index] = loginAccountLine(\@target);
      $user_id = $link_id;
      print $WRITE @rows or return '500:ユーザー情報を保存できませんでした。';
    }
    elsif (@owners) {
      # 旧IDと新IDが残っている場合は従来と同じく旧IDでログインする。
      my ($legacy_id) = grep { $_ eq $subject } @owners;
      return '409:この外部アカウントの連携先を一意に確認できません。'
        if @owners > 1 && !defined $legacy_id;
      return '400:登録の有効期限が切れました。ログイン画面からやり直してください。'
        if $registration && !checkToken($registration->{ticket}, $registration->{scope});
      $user_id = $legacy_id // $owners[0];
      $$generation = $owner_generations{$user_id} if $generation;
    }
    elsif ($registration && !$reserved && !registrationIdError($id)) {
      my $key_error = registrationKeyError($registration->{registerkey});
      return "403:$key_error" if $key_error;
      return '400:登録の有効期限が切れました。ログイン画面からやり直してください。'
        unless checkToken($registration->{ticket}, $registration->{scope});
      print $WRITE join('<>', $id, '', $name, $mail, time, 'Account', "$provider:$subject", "\n")
        or return '500:ユーザー情報を保存できませんでした。';
      $user_id = $id;
      $$generation = '' if $generation;
    }
    return;
  };
  if (defined $link_id) {
    overwriteFile(userFilePathForWrite(), $update, 0600);
  }
  elsif ($registration) {
    appendFile(userFilePathForWrite(), sub {
      my ($WRITE) = @_;
      open my $READ, '<', $set::userfile or error('500:ユーザー一覧を開けませんでした。');
      my $err = $update->($READ, $WRITE);
      error($err) if $err;
    }, 0600);
  }
  else {
    if (!open(my $READ, '<', $set::userfile)) {
      return if $!{ENOENT};
      error('500:ユーザー一覧を開けませんでした。');
    }
    else {
      my $err = $update->($READ);
      error($err) if $err;
    }
  }

  if (defined $user_id && $set::player_dir && !defined $link_id) {
    my $dir = $set::player_dir.$user_id;
    mkdir $dir unless -d $dir;
    if (sysopen(my $FH, "$dir/data.cgi", O_WRONLY | O_CREAT | O_EXCL)) {
      print $FH "id<>$user_id\nname<>$name\n";
      close($FH);
    }
    elsif (!-f "$dir/data.cgi") {
      error('500:プレイヤー情報を保存できませんでした。');
    }
  }
  return $user_id;
}

1;
