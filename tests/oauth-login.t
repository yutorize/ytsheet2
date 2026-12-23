use strict;
use warnings;
use utf8;
use File::Temp qw(tempdir);
use FindBin;
use Test::More;
no warnings 'once';

binmode Test::More->builder->output, ':encoding(UTF-8)';
binmode Test::More->builder->failure_output, ':encoding(UTF-8)';
binmode Test::More->builder->todo_output, ':encoding(UTF-8)';

my $workdir = tempdir('oauth-login-XXXXXXXX', DIR => "$FindBin::Bin/..", CLEANUP => 1);
open my $config, '>', "$workdir/config.cgi" or die $!;
print $config <<'CONFIG';
package set;
our $masterid = '12345';
our @shared_master_ids = qw(OtherSiteAdmin ReservedAdmin);
1;
CONFIG
close $config or die $!;

our $core_dir = "$FindBin::Bin/../_core";
my $defaults = "$core_dir/lib/config-default.pl";
{
  local $core_dir = $workdir;
  require $defaults;
}
require "$core_dir/lib/subroutine.pl";
require "$core_dir/lib/oauth.pl";

$set::userfile = "$workdir/users.cgi";
$set::login_users = "$workdir/login_users.cgi";
$set::tokenfile = "$workdir/token.cgi";
$set::cookie = 'ytsheet_auth_test';
%set::oauth_providers = map {
  $_ => { client_id => 'test', client_secret => 'test', redirect_url => 'https://example.test/oauth.cgi' }
} qw(Google Discord X);

my $password = 'TestPassword';
my $hash = encrypt($password);
open my $users, '>', $set::userfile or die $!;
print $users "12345<>${hash}<>Local<>local\@example.test<>1<>\n";
print $users "56789<><>Legacy<>legacy\@example.test<>1<>Google<>\n";
for my $provider (qw(Google Discord X)) {
  my $id = 'oauth-'.lc($provider).'-12345';
  print $users "$id<><>$provider<><>1<>Account<>$provider:12345<>\n";
}
close $users or die $!;

ok(passwordLoginEnabled(), '外部サービスとパスワードログインを併用できる');
like(createSalt(16, 1), qr/\A[.\/0-9A-Za-z]{16}\z/, 'crypt() 用ソルトには対応する文字だけを使う');
like(secureRandomHex(16), qr/\A[0-9a-f]{32}\z/, '認証用の乱数を既存の16進表現で返す');

subtest '外部ログインボタンに画像とインラインSVGを指定できる' => sub {
  local $set::skin_tmpl = "$core_dir/skin/_common/form.html";
  local $ENV{HTTP_COOKIE} = '';
  local %::in = (mode => 'login');
  local %set::oauth_login_buttons = (
    Google => { button_image => '/assets/google.png?light&ja', label => 'Google <ログイン>', logo => '/ignored.svg' },
    Discord => { svg => '<svg viewBox="0 0 24 24"><path d="M0 0h24v24z"/></svg>', logo => '/ignored.svg' },
    X => { logo => '/assets/x.svg' },
  );
  my $render_login = sub {
    my $output = '';
    open my $stdout, '>:encoding(UTF-8)', \$output or die $!;
    {
      local *STDOUT = $stdout;
      do "$core_dir/lib/form.pl" or die $@ || $!;
    }
    close $stdout or die $!;
    return Encode::decode('UTF-8', $output);
  };
  my $page = $render_login->();
  like($page, qr{href="\./oauth\.cgi\?provider=Google">\s*<img src="/assets/google\.png\?light&amp;ja" alt="Google &lt;ログイン&gt;">},
    'ボタン画像とエスケープした代替テキストを表示する');
  like($page, qr{href="\./oauth\.cgi\?provider=Discord">\s*<span class="oauth-login-logo" aria-hidden="true"><svg.*?</svg></span>\s*<span>Discordでログイン</span>}s,
    'SVG要素とログインのラベルを表示する');
  like($page, qr{href="\./oauth\.cgi\?provider=X">\s*<span class="oauth-login-logo"><img src="/assets/x\.svg" alt=""></span>\s*<span>Xでログイン</span>},
    'ロゴ画像とログインのラベルを表示する');
  unlike($page, qr{/ignored\.svg}, 'ボタン画像やインラインSVGを優先する');

  local %set::oauth_providers;
  local $set::oauth_service = 'Discord';
  local $set::oauth_client_id = 'test';
  local $set::oauth_secret_id = 'test';
  local $set::oauth_redirect_url = 'https://example.test/oauth.cgi';
  $page = $render_login->();
  like($page, qr{provider=Discord">\s*<span[^>]*><svg}, '旧設定のプロバイダーにも表示設定を適用する');
  unlike($page, qr{provider=(?:Google|X)"}, '表示設定だけがあるプロバイダーは表示しない');

  local %set::oauth_login_buttons;
  like($render_login->(), qr{provider=Discord">\s*<span>Discordでログイン</span>}, '表示設定がなくてもログインボタンを表示する');
};

SKIP: {
  skip 'Windowsでは実際のシステムAPIを使う', 1 if $^O eq 'MSWin32';
  subtest 'Windowsの認証用乱数はシステムAPIから取得する' => sub {
    no warnings 'redefine';
    local $^O = 'MSWin32';
    local $INC{'Win32/API.pm'} = __FILE__;
    local *error = sub { die $_[0] };
    local *Win32::API::VERSION = sub {};
    local *Win32::API::More::new = sub {
      is_deeply([@_[1..4]], ['bcrypt.dll', 'BCryptGenRandom', 'NPII', 'I'], 'Windowsの乱数APIを呼び出す');
      return bless {}, shift;
    };
    my $status = 0;
    local *Win32::API::More::Call = sub {
      is_deeply([@_[1, 3, 4]], [0, 4, 0x02], '既定の乱数生成器で指定バイト数を要求する');
      $_[2] = "\x00\x7f\x80\xff";
      return $status;
    };
    is(secureRandomHex(4), '007f80ff', 'バイナリの乱数を16進表現に変換する');
    $status = 0xc0000001;
    eval { secureRandomHex(4) };
    like($@, qr/^500:/, '乱数APIが失敗したときは認証処理を中止する');
  };
}

subtest '両方の新規登録で使うIDの条件' => sub {
  ok(!registrationIdError('A'), '半角英数字1文字を使用できる');
  ok(!registrationIdError('aB0123' x 10 . '7890'), '64文字まで使用できる');
  ok(!registrationIdError('00'), '0を含む複数文字のIDを使用できる');
  ok(registrationIdError('0'), '0だけのIDは使用できない');
  ok(registrationIdError(''), '空欄のIDは使用できない');
  ok(registrationIdError('a' x 65), '65文字のIDは使用できない');
  ok(registrationIdError('A_b'), '記号は使用できない');
  ok(registrationIdError('Ａ１'), '全角英数字は使用できない');
  local $set::masterid = 'AdminAccount';
  local @set::reserved_registration_ids = ('OtherAdmin');
  ok(registrationIdError('AdminAccount'), 'この設置先の管理者IDは一般登録で予約される');
  ok(registrationIdError('OtherAdmin'), '共有先の予約IDも一般登録で予約される');
};

subtest '管理者IDの権限と予約を設置先間で共有する' => sub {
  ok(isMasterAccount('12345'), '共通設定の masterid だけで管理できる');
  ok(!isMasterAccount('OtherSiteAdmin'), '予約だけでは管理権限を付けない');
  ok(registrationIdError('ReservedAdmin'), 'まだ存在しないアカウントのIDも予約する');
  {
    local $set::masterid = 'OtherSiteAdmin';
    ok(isMasterAccount('OtherSiteAdmin'), '設置先で選んだ予約済みのIDで管理できる');
    ok(!isMasterAccount('12345'), '設置先の設定で共通の管理者を上書きできる');
    ok(registrationIdError('12345'), '上書きした設置先でも共通の管理者IDを予約する');
  }
  {
    local $set::masterid = '';
    ok(!isMasterAccount('12345'), '設置先で管理者IDによる権限を無効にできる');
    ok(registrationIdError('12345'), '管理者を無効にした設置先でも共通の管理者IDを予約する');
  }
  {
    local $set::masterid = 'UnreservedAdmin';
    local @set::shared_master_ids = ('UnreservedAdmin');
    ok(!isMasterAccount('UnreservedAdmin'), '設置先から共通の予約一覧を上書きできない');
  }
  {
    no warnings 'redefine';
    local *error = sub { die $_[0] };
    local %::in = (mode => 'register', id => 'ReservedAdmin');
    do "$core_dir/lib/register.pl";
    like($@, qr/^400:/, 'パスワードの新規登録で共通の予約IDを拒否する');
  }
};

ok(!canResetPassword(12345, $hash, ''), '旧形式の数字のみのIDは認証元を確認するまで再設定できない');
ok(canResetPassword('local1', $hash, ''), '英字を含む旧形式のパスワードIDは再設定できる');
{
  local $set::legacy_numeric_ids_are_password_accounts = 1;
  ok(!canResetPassword(12345, $hash, ''), 'OAuthを使う設置先では認証元を確認する');
  local %set::oauth_providers;
  ok(canResetPassword(12345, $hash, ''), '由来が確認できたパスワード専用の一覧では旧IDを再設定できる');
  ok(!canResetPassword(56789, $hash, 'Google'), '記録済みのOAuthアカウントはパスワード再設定から除外される');
}
my $password_key = getKey('12345', $password);
ok($password_key, '旧形式の数字のみのIDでパスワードログインできる');
my (undef, $confirmed_hash, undef, undef, undef, $source) = getLoginAccount('12345');
is($source, 'Password', 'パスワードの確認後に認証元を記録する');
ok(canResetPassword(12345, $confirmed_hash, $source), '認証元の記録後はパスワードを再設定できる');

is(oauthUserId('Google', { id => '56789', name => 'Legacy' }), '56789', '認証元を記録した旧OAuthアカウントのIDを保持する');
my %ids = map { $_ => oauthUserId($_, { id => '12345', name => $_ }) } qw(Google Discord X);
is($ids{Google}, 'oauth-google-12345', 'GoogleとパスワードのIDを分離する');
is($ids{Discord}, 'oauth-discord-12345', 'DiscordのIDを分離する');
is($ids{X}, 'oauth-x-12345', 'XのIDを分離する');
is(oauthUserId('X', { id => '12345', name => 'X' }), $ids{X}, '同じ外部アカウントを再利用する');

subtest '初回の外部認証は利用者が選んだIDで登録する' => sub {
  no warnings 'redefine';
  local *error = sub { die $_[0] };
  my $profile = { id => '88888', name => 'User' };
  ok(!defined oauthUserId('Google', $profile), '外部認証直後はアカウントを作成しない');

  my $scope = oauthRegistrationScope('Google', $set::oauth_providers{Google});
  my $ticket = secureRandomHex(32);
  storeToken($ticket, time + 60, $scope,
             MIME::Base64::encode_base64url(JSON::PP::encode_json($profile)));
  is_deeply(oauthRegistrationProfile($ticket, $scope), $profile, '認証済みの情報を登録時に読み込む');

  my $registration = { id => 'ReservedAdmin', ticket => $ticket, scope => $scope };
  ok(!defined oauthUserId('Google', $profile, undef, $registration), 'OAuthの新規登録で共通の予約IDを拒否する');
  $registration->{id} = '12345';
  ok(!defined oauthUserId('Google', $profile, undef, $registration), '使用済みのIDは登録できない');
  is_deeply(oauthRegistrationProfile($ticket, $scope), $profile, 'IDの重複時は登録をやり直せる');
  $registration->{id} = 'ChosenID42';
  is(oauthUserId('Google', $profile, undef, $registration), 'ChosenID42', '希望のIDを使って登録する');
  ok(!defined oauthRegistrationProfile($ticket, $scope), '登録済みの認証情報は再利用できない');
  is(oauthUserId('Google', $profile), 'ChosenID42', '2回目からは登録済みのIDでログインする');

  eval { oauthUserId('Google', $profile, undef, $registration) };
  like($@, qr/^400:/, '使用済みの登録情報は再送しても利用できない');
};

subtest 'OAuthの新規登録で設定済みの登録キーを確認する' => sub {
  no warnings 'redefine';
  local *error = sub { die $_[0] };
  local $set::registerkey = 'InviteKey';
  local $set::lib_form = "$core_dir/lib/form.pl";
  local $set::skin_tmpl = "$core_dir/skin/_common/form.html";
  my $profile = { id => '77777', name => 'Invited', guild => '' };
  my $config = $set::oauth_providers{Google};
  my $ticket = secureRandomHex(32);
  my $scope = oauthRegistrationScope('Google', $config);
  storeToken($ticket, time + 60, $scope,
             MIME::Base64::encode_base64url(JSON::PP::encode_json($profile)));
  local $ENV{HTTP_COOKIE} = (split /;/, oauthCookie('Google', $config, $ticket, '+10m', 'register'))[0];

  my $request = sub {
    my ($method, $key) = @_;
    my %fields = (provider => 'Google', _token => Digest::SHA::sha256_hex("oauth-register:$ticket"),
                  id => 'InvitedUser', registerkey => $key);
    local *param = sub { return $fields{$_[0]} };
    delete local $INC{$set::lib_form};
    my $response = '';
    open my $output, '>:encoding(UTF-8)', \$response or die $!;
    {
      local *STDOUT = $output;
      registerOAuthAccount($method);
    }
    close $output or die $!;
    return Encode::decode('UTF-8', $response);
  };

  my $form = $request->('GET');
  like($form, qr/name="registerkey" required/, '登録キー欄を必須で表示する');
  unlike($form, qr/InviteKey/, '設定済みのキーをフォームへ出力しない');
  {
    local $set::registerkey = '';
    unlike($request->('GET'), qr/name="registerkey"/, '登録キーの設定が空欄の場合は欄を表示しない');
  }

  for my $key (undef, 'IncorrectKey') {
    my $response = $request->('POST', $key);
    like($response, qr/^Status: 403 Forbidden\n/, '未入力または不一致のキーを拒否する');
    like($response, qr/登録キーが間違っています。/, '登録画面で理由を表示する');
    like($response, qr/value="InvitedUser"/, '入力済みのIDで再試行できる');
    unlike($response, qr/IncorrectKey/, '送信されたキーを画面に再表示しない');
  }
  ok(!defined oauthUserId('Google', $profile), '誤ったキーではアカウントを作成しない');
  eval { oauthUserId('Google', $profile, undef, { id => 'InvitedUser', ticket => $ticket, scope => $scope }) };
  like($@, qr/^403:/, '保存処理でも登録キーを確認する');
  like($request->('POST', 'InviteKey'), qr/^Status: 303 See Other\n/, '正しいキーで同じ登録を再試行できる');
  is(oauthUserId('Google', $profile), 'InvitedUser', '登録済みの外部アカウントでのログインにキーは不要');
  is(oauthUserId('Discord', $profile, { id => 'InvitedUser' }), 'InvitedUser', '既存アカウントへの追加連携にキーは不要');
};

sub session_cookie {
  my ($header) = @_;
  return ($header =~ /\ASet-Cookie: ([^;]+)/)[0];
}

my $password_cookie = session_cookie(startLoginSession('12345', 'Password', '', $password_key));
my $google_cookie = session_cookie(startLoginSession($ids{Google}, 'Google', ''));
my $x_cookie = session_cookie(startLoginSession($ids{X}, 'X', ''));
my $unrestricted_discord = session_cookie(startLoginSession($ids{Discord}, 'Discord', ''));
my $verified_discord;
{
  local @set::oauth_discord_login_servers = ('15');
  $verified_discord = session_cookie(startLoginSession($ids{Discord}, 'Discord', '15'));
}

for my $session (
  [ $password_cookie, '12345' ], [ $google_cookie, $ids{Google} ],
  [ $x_cookie, $ids{X} ], [ $unrestricted_discord, $ids{Discord} ],
) {
  local $ENV{HTTP_COOKIE} = $session->[0];
  is(check(), $session->[1], "併用設定で $session->[1] のセッションを受け入れる");
}

{
  local %set::oauth_providers = (Discord => $set::oauth_providers{Discord});
  local $set::password_login = 0;
  local @set::oauth_discord_login_servers = ('15');
  for my $cookie ($password_cookie, $google_cookie, $x_cookie, $unrestricted_discord) {
    local $ENV{HTTP_COOKIE} = $cookie;
    is(check(), 0, '制限された設置先では条件を満たすセッションが必要');
  }
  local $ENV{HTTP_COOKIE} = $verified_discord;
  is(check(), $ids{Discord}, '所属を確認したセッションを受け入れる');
}

endLoginSessions('12345');
{
  local $ENV{HTTP_COOKIE} = $password_cookie;
  is(check(), 0, 'アカウントのセッションを削除できる');
}
{
  local $ENV{HTTP_COOKIE} = $google_cookie;
  is(check(), $ids{Google}, 'セッション削除は別のアカウントに影響しない');
}

subtest 'パスワードと3サービスを同じIDに連携できる' => sub {
  my %subjects = (Google => '44444', Discord => '44444', X => '44444');
  for my $provider (sort keys %subjects) {
    my $profile = { id => $subjects{$provider}, name => 'Profile' };
    is(oauthUserId($provider, $profile, { id => '12345' }), '12345', "$provider を既存のIDに連携する");
    is(oauthUserId($provider, $profile), '12345', "$provider のログインで同じIDを取得する");
    my $cookie = session_cookie(startLoginSession('12345', $provider, ''));
    local $ENV{HTTP_COOKIE} = $cookie;
    is(check(), '12345', "$provider のセッションも同じIDになる");
  }
  my (undef, $hash, $name, $mail, undef, $source, $stored) = getLoginAccount('12345');
  is_deeply(accountOAuthIdentities('12345', $source, $stored), \%subjects, '3サービスの連携を保存する');
  ok(verifyCrypt($password, $hash), 'パスワードを引き続き使える');
  is($name, 'Local', '表示名を維持する');
  is($mail, 'local@example.test', 'メールアドレスを維持する');
  ok(updatePasswordRecord('12345', $hash, encrypt('ChangedPassword')), '連携後のパスワードを更新する');
  is(oauthUserId('X', { id => '44444' }), '12345', 'パスワード更新後も連携を維持する');
};

subtest '移行済みのOAuthアカウントに認証先を追加できる' => sub {
  is(oauthUserId('Discord', { id => '99999' }, { id => '56789' }), '56789', '従来のアカウントIDを保持する');
  is(oauthUserId('Google', { id => '56789' }), '56789', '元の認証先を保持する');
  my (undef, $hash, undef, undef, undef, $source) = getLoginAccount('56789');
  ok(!userHasPassword($hash, $source), '外部サービスの連携だけではパスワードは設定されない');
};

subtest '連携済みの外部IDの移動と上書きを拒否する' => sub {
  no warnings 'redefine';
  local *error = sub { die $_[0] };
  eval { oauthUserId('X', { id => '12345' }, { id => '56789' }) };
  like($@, qr/^409:/, '別アカウントの認証先は移動しない');
  eval { oauthUserId('Google', { id => '67890' }, { id => '56789' }) };
  like($@, qr/^409:/, '同じサービスの連携先は上書きしない');
  is(oauthUserId('X', { id => '12345' }), $ids{X}, '元の所有アカウントでログインできる');
  is(oauthUserId('Google', { id => '56789' }), '56789', '元の連携先を保持する');
};

subtest '外部連携は開始時のログインセッションに限定する' => sub {
  no warnings 'redefine';
  local *error = sub { die $_[0] };
  my $state = 'Google-link-'.secureRandomHex(32);
  my $second_cookie = session_cookie(startLoginSession($ids{Google}, 'Google', ''));
  local $ENV{HTTP_COOKIE} = $google_cookie;
  my $binding = accountActionToken(getLoginSession(), $state);
  is(checkOAuthLinkSession($state, $binding)->{id}, $ids{Google}, '開始時のセッションで連携できる');
  local $ENV{HTTP_COOKIE} = $second_cookie;
  eval { checkOAuthLinkSession($state, $binding) };
  like($@, qr/^403:/, '同じアカウントでも、別のセッションからは連携できない');
};

subtest '有効なセッションであれば再ログインなしで外部連携を追加できる' => sub {
  no warnings 'redefine';
  local *error = sub { die $_[0] };
  local $set::login_users = "$workdir/link-sessions.cgi";
  local $set::skin_tmpl = "$core_dir/skin/_common/form.html";
  local $ENV{HTTP_COOKIE} = session_cookie(startLoginSession($ids{Google}, 'Google', ''));
  open my $issued, '<', $set::login_users or die $!;
  my @record = split /<>/, <$issued>;
  close $issued or die $!;
  my $age_session = sub {
    my ($days) = @_;
    $record[2] = time - 86400 * $days;
    open my $sessions, '>', $set::login_users or die $!;
    print $sessions join '<>', @record;
    close $sessions or die $!;
  };
  $age_session->(364);
  my $session = getLoginSession();
  ok(!isRecentLogin($session), 'ほかの操作に使う15分の判定は維持する');

  my $form = '';
  {
    local %::in = (mode => 'option');
    open my $output, '>:encoding(UTF-8)', \$form or die $!;
    local *STDOUT = $output;
    do "$core_dir/lib/form.pl" or die $@ || $!;
  }
  my ($token) = $form =~ /name="provider" value="X"\s*>\s*<input type="hidden" name="_token" value="([0-9a-f]+)"/;
  is($token, accountActionToken($session, 'oauth-link'), 'アカウント画面で連携ボタンを表示する');
  unlike($form, qr/name="mode" value="passadd"/, 'パスワード追加のボタンは表示しない');

  local $ENV{REQUEST_METHOD} = 'POST';
  local *request_method = sub { return 'POST' };
  my %params = (mode => 'link', provider => 'X', _token => $token);
  local *param = sub { return $params{$_[0]} };
  my $response = '';
  {
    open my $output, '>', \$response or die $!;
    local *STDOUT = $output;
    runOAuthLogin();
  }
  my ($state) = $response =~ /^Location: .*?[?&]state=(X-link-[0-9a-f]+)/mi;
  ok($state, '連携を開始できる');
  my $binding = accountActionToken($session, $state);
  is(checkOAuthLinkSession($state, $binding)->{id}, $session->{id}, '同じセッションでコールバックを受け付ける');

  $age_session->(365);
  {
    open my $output, '>', \$response or die $!;
    local *STDOUT = $output;
    eval { runOAuthLogin() };
  }
  like($@, qr/^401:/, '失効したセッションでは連携を開始できない');
  eval { checkOAuthLinkSession($state, $binding) };
  like($@, qr/^403:/, '開始後にセッションが失効した場合はコールバックを拒否する');
};

subtest 'HTTPSで発行・削除するログインCookieを保護する' => sub {
  local $ENV{HTTPS} = 'on';
  local $ENV{SERVER_PORT} = 80;
  for my $header (setCookie('test', '12345', 'key', '+365d'), setCookie('test', '', '', '-1d')) {
    like($header, qr/;\s*httponly(?:;|\s|$)/i, 'HttpOnlyを付与する');
    like($header, qr/;\s*secure(?:;|\s|$)/i, 'HTTPSではSecureを付与する');
    like($header, qr/;\s*samesite=Lax(?:;|\s|$)/i, 'SameSite=Laxを付与する');
  }
  local $ENV{HTTPS} = 'off';
  unlike(setCookie('test', '12345', 'key', '+365d'), qr/;\s*secure(?:;|\s|$)/i, 'HTTPのテスト環境でもCookieを使える');
};

subtest 'Cookieを保護する前のセッションを受け入れない' => sub {
  my $old_key = secureRandomHex(32);
  open my $sessions, '>>', $set::login_users or die $!;
  print $sessions "12345<>$old_key<>".time."<>Password<><>\n";
  close $sessions or die $!;
  local $ENV{HTTP_COOKIE} = session_cookie(setCookie($set::cookie, '12345', $old_key, '+365d'));
  is(check(), 0, '旧形式のログイン情報には再ログインが必要');
  $ENV{HTTP_COOKIE} = session_cookie(startLoginSession('12345', 'Password', ''));
  is(check(), '12345', '再発行したログイン情報を受け入れる');
};

subtest '再設定先は明示設定、OAuth設定、CGIのサーバー情報の順で決まる' => sub {
  no warnings 'redefine';
  local *info = sub { die "success\n" };
  local *error = sub { die $_[0] };
  my $mail;
  local *sendmail = sub { $mail = $_[2] };
  local %::in = (id => '12345');
  local $ENV{HTTP_HOST} = 'other.example.test';
  local $ENV{HTTP_X_FORWARDED_HOST} = 'forwarded.example.test';
  local $ENV{SERVER_NAME} = 'cgi.example.test';
  local $ENV{SERVER_PORT} = 443;
  local $ENV{SCRIPT_NAME} = '/game/index.cgi';
  local $ENV{HTTPS} = 'on';

  local $set::password_reset_url = '';
  local $set::oauth_service = '';
  local %set::oauth_providers;
  do "$core_dir/lib/reminder.pl";
  is($@, "success\n", 'パスワード専用の設置先は追加設定なしで再設定メールを送信する');
  like($mail, qr{^https://cgi\.example\.test/game/index\.cgi\?mode=reset&code=12345-[a-f0-9]{64}$}m,
    '再設定先にCGIのサーバー名と設置パスを使用する');

  {
    local $ENV{HTTPS} = 'off';
    local $ENV{SERVER_PORT} = 8080;
    is(passwordResetUrl()->as_string, 'http://cgi.example.test:8080/game/index.cgi',
      'HTTPで稼働する設置先と非標準のポートにも対応する');
  }
  {
    local $ENV{SERVER_NAME} = '2001:db8::1';
    is(passwordResetUrl()->as_string, 'https://[2001:db8::1]/game/index.cgi', 'CGIのIPv6アドレスにも対応する');
  }
  {
    local $ENV{SERVER_NAME};
    ok(!passwordResetUrl(), 'サーバー名が取得できない場合はリクエストヘッダーで代用しない');
  }

  my $config = { client_id => 'test', client_secret => 'test',
                 redirect_url => 'https://oauth.example.test/game/oauth.cgi' };
  %set::oauth_providers = (Google => $config, X => $config);
  do "$core_dir/lib/reminder.pl";
  is($@, "success\n", '同じOAuthコールバックURLを再利用してメールを送信する');
  like($mail, qr{^https://oauth\.example\.test/game/index\.cgi\?mode=reset&code=12345-[a-f0-9]{64}$}m,
    '再設定先にはOAuthのコールバック先と同じディレクトリを使う');

  $set::password_reset_url = 'https://public.example.test/game/index.cgi';
  do "$core_dir/lib/reminder.pl";
  is($@, "success\n", '設定済みの公開URLでメールを送信する');
  like($mail, qr{^https://public\.example\.test/game/index\.cgi\?mode=reset&code=12345-[a-f0-9]{64}$}m,
    '明示した再設定URLを優先する');

  undef $mail;
  $set::password_reset_url = 'http://public.example.test/game/index.cgi';
  do "$core_dir/lib/reminder.pl";
  like($@, qr/^500:/, 'HTTPで明示されたURLは受け付けない');
  ok(!defined $mail, '明示した設定が無効ならOAuthのURLで代用しない');

  for my $port ('abc', '0', '65536') {
    local $set::password_reset_url = "https://public.example.test:$port/game/index.cgi";
    ok(!passwordResetUrl(), "無効なポート $port を拒否する");
  }
  {
    local $set::password_reset_url = 'https://public.example.test:8443/game/index.cgi';
    is(passwordResetUrl()->port, 8443, '有効な明示ポートを保持する');
    $set::password_reset_url = 'https://[2001:db8::1]:443/game/index.cgi';
    is(passwordResetUrl()->port, 443, 'IPv6アドレス付きのURLも有効なポートを受け入れる');
    $set::password_reset_url = 'https://[2001:db8:::1]/game/index.cgi';
    ok(!passwordResetUrl(), '書式が不正なIPv6アドレスを拒否する');
    $set::password_reset_url = 'https://[example.test]/game/index.cgi';
    ok(!passwordResetUrl(), 'IPv6アドレスの位置に指定されたホスト名を拒否する');
  }

  $set::password_reset_url = '';
  $set::oauth_providers{X} = { %$config, redirect_url => 'https://oauth.example.test/another/oauth.cgi' };
  is(passwordResetUrl()->as_string, 'https://cgi.example.test/game/index.cgi',
    'OAuthのコールバックURLが一致しない場合もCGIのサーバー情報を使用する');
  delete $set::oauth_providers{Google};
  $set::oauth_providers{X} = { %$config, redirect_url => 'http://oauth.example.test/game/oauth.cgi' };
  is(passwordResetUrl()->as_string, 'https://cgi.example.test/game/index.cgi',
    'HTTPのOAuthコールバックURLよりCGIのサーバー情報を使用する');

  %set::oauth_providers = ();
  local $set::oauth_service = 'Google';
  local $set::oauth_client_id = 'test';
  local $set::oauth_secret_id = 'test';
  local $set::oauth_redirect_url = 'https://legacy.example.test/game/oauth.cgi';
  is(passwordResetUrl()->as_string, 'https://legacy.example.test/game/index.cgi',
    '旧形式の単一OAuth設定も再利用する');
};

subtest 'メール送信コマンドの失敗時は完了を表示せず再設定トークンを失効させる' => sub {
  no warnings 'redefine';
  local *info = sub { die "success\n" };
  local *error = sub { die $_[0] };
  my $mailer = "$workdir/test-sendmail";
  open my $script, '>', $mailer or die $!;
  print $script <<'SH';
#!/bin/sh
cat > "$YTSHEET_TEST_MAIL_FILE"
printf 'test mail diagnostic\n'
exit "$YTSHEET_TEST_MAIL_EXIT"
SH
  close $script or die $!;
  chmod 0700, $mailer or die $!;
  local $set::sendmail = '"$YTSHEET_TEST_MAILER"';
  local $ENV{YTSHEET_TEST_MAILER} = $mailer;
  local $ENV{YTSHEET_TEST_MAIL_FILE} = "$workdir/mail.txt";
  local $ENV{YTSHEET_TEST_MAIL_EXIT} = 75;
  local $set::password_reset_url = 'https://example.test/index.cgi';
  local %::in = (id => '12345');
  do "$core_dir/lib/reminder.pl";
  like($@, qr/^500:メールを送信できませんでした。/, '再設定メールの送信失敗を表示する');

  open my $sent, '<', $ENV{YTSHEET_TEST_MAIL_FILE} or die $!;
  my ($link) = grep { /[?&]code=/ } <$sent>;
  close $sent or die $!;
  my ($token) = $link =~ /[?&]code=(12345-[0-9a-f]{64})/;
  ok(defined $token, '失敗したメールで発行したトークンを取得する');
  my @account = getLoginAccount('12345');
  ok(!checkToken($token, passwordResetScope(\@account)), '送信に失敗した再設定トークンは使えない');

  %::in = (mail => 'local@example.test');
  do "$core_dir/lib/reminder.pl";
  like($@, qr/^500:メールを送信できませんでした。/, 'ID通知メールの送信失敗を表示する');

  my $program = <<'PERL';
require shift @ARGV;
$set::sendmail = q{"$YTSHEET_TEST_MAILER"};
$set::admimail = 'fixture@example.test';
my $sent = sendmail('fixture@example.test', 'Fixture', 'Fixture');
print $sent ? "success\n" : "failure\n";
PERL
  open my $child, '-|', $^X, '-e', $program, "$core_dir/lib/subroutine.pl" or die $!;
  my $response = do { local $/; <$child> };
  close $child or die $!;
  is($response, "failure\n", 'メール送信コマンドの標準出力がCGI出力に混ざらない');

  $ENV{YTSHEET_TEST_MAIL_EXIT} = 0;
  do "$core_dir/lib/reminder.pl";
  is($@, "success\n", '送信に成功したときは完了を表示する');
};

subtest 'パスワードの再設定で以前のセッションとURLを失効させる' => sub {
  no warnings 'redefine';
  local *info = sub { die "success\n" };
  local *error = sub { die $_[0] };
  local %::in;

  my @account = getLoginAccount('12345');
  my $scope = passwordResetScope(\@account);
  my $first_code = '12345-'.secureRandomHex(32);
  my $second_code = '12345-'.secureRandomHex(32);
  storeToken($_, time + 60, $scope) for ($first_code, $second_code);
  my ($old_key, $old_generation) = getKey('12345', 'ChangedPassword');
  my $old_password_cookie = session_cookie(startLoginSession('12345', 'Password', '', $old_key, $old_generation));
  my $old_oauth_cookie = session_cookie(startLoginSession('12345', 'Google', ''));
  local $ENV{HTTP_COOKIE};

  %::in = (code => $first_code, password => 'RecoveredPassword', password_confirm => 'RecoveredPassword');
  do "$core_dir/lib/reminder.pl";
  is($@, "success\n", '最初のURLで再設定できる');
  @account = getLoginAccount('12345');
  isnt(passwordResetScope(\@account), $scope, '再設定後は以前のURLの有効範囲が一致しない');

  $::in{code} = $second_code;
  do "$core_dir/lib/reminder.pl";
  like($@, qr/^400:/, '再設定前に発行した別のURLは使えない');
  for my $cookie ($old_password_cookie, $old_oauth_cookie) {
    local $ENV{HTTP_COOKIE} = $cookie;
    is(check(), 0, '再設定前に発行したセッションは使えない');
  }
  eval { startLoginSession('12345', 'Password', '', $old_key, $old_generation) };
  like($@, qr/^401:/, '再設定前のパスワード認証結果からセッションを発行できない');
  eval { oauthUserId('X', { id => '44444' }, { id => '12345', generation => $old_generation }) };
  like($@, qr/^401:/, '再設定前のセッションから認証先を追加できない');

  my ($key, $generation) = getKey('12345', 'RecoveredPassword');
  ok($key, '再設定したパスワードでログインできる');
  is(oauthUserId('X', { id => '44444' }, { id => '12345', generation => $generation }),
    '12345', '再ログイン後は連携できる');
  is((getLoginAccount('12345'))[7], $generation, '連携しても再設定後のセッション世代を保持する');
  for my $cookie (
    session_cookie(startLoginSession('12345', 'Password', '', $key, $generation)),
    session_cookie(startLoginSession('12345', 'Google', '')),
  ) {
    local $ENV{HTTP_COOKIE} = $cookie;
    is(check(), '12345', '再ログインしたセッションは使える');
  }
};

subtest 'パスワード変更とメールアドレス変更で過去の認証情報を失効させる' => sub {
  no warnings 'redefine';
  local *info = sub { die "success\n" };
  local *error = sub { die $_[0] };
  local %::in;
  local $ENV{REQUEST_METHOD} = 'POST';
  my ($old_key, $old_generation) = getKey('12345', 'RecoveredPassword');
  local $ENV{HTTP_COOKIE} = session_cookie(startLoginSession('12345', 'Password', '', $old_key, $old_generation));
  my $old_oauth_cookie = session_cookie(startLoginSession('12345', 'Google', ''));
  my @account = getLoginAccount('12345');
  my $first_reset_scope = passwordResetScope(\@account);
  my $initial_mail = $account[3];
  my $form = "$workdir/form.pl";
  open my $FORM, '>', $form or die $!;
  print $FORM "1;\n";
  close $FORM or die $!;
  local $set::lib_form = $form;

  for my $mail ('new@example.test', $initial_mail) {
    %::in = (mode => 'option', _token => accountActionToken(getLoginSession(), 'account-info'), name => 'Local', mail => $mail);
    ok(do("$core_dir/lib/register.pl"), 'メールアドレスの変更を保存できる') or diag($@);
  }
  @account = getLoginAccount('12345');
  is($account[3], $initial_mail, '元のメールアドレスに戻せる');
  isnt(passwordResetScope(\@account), $first_reset_scope, '元のメールアドレスに戻しても以前のURLは失効したまま');

  my $reset_scope = passwordResetScope(\@account);
  %::in = (mode => 'passchange', _token => accountActionToken(getLoginSession(), 'passchange'),
           password => 'RecoveredPassword', new_password => 'FinalPassword', new_password_confirm => 'FinalPassword');
  my $header = '';
  {
    open my $output, '>', \$header or die $!;
    local *STDOUT = $output;
    do "$core_dir/lib/register.pl";
  }
  is($@, "success\n", 'パスワードを変更できる');
  like($header, qr/^Set-Cookie: /m, '操作中のCookieも失効させる');
  is(check(), 0, 'パスワード変更前のセッションを拒否する');
  {
    local $ENV{HTTP_COOKIE} = $old_oauth_cookie;
    is(check(), 0, 'パスワード変更前に発行した外部認証セッションも拒否する');
  }
  eval { startLoginSession('12345', 'Password', '', $old_key, $old_generation) };
  like($@, qr/^401:/, '変更前のパスワード認証結果からセッションを発行できない');
  @account = getLoginAccount('12345');
  isnt(passwordResetScope(\@account), $reset_scope, '変更前の再設定URLの有効範囲が一致しない');
  ok(getKey('12345', 'FinalPassword'), '変更後のパスワードでログインできる');
};

open my $tokens, '>', $set::tokenfile or die $!;
my $expiry = time + 60;
print $tokens "registration<>${expiry}<>\npassword<>${expiry}<>password-reset<>\n";
close $tokens or die $!;
ok(checkToken('registration'), '登録トークンを従来の用途で利用できる');
ok(!checkToken('password'), '再設定トークンは割り当てられた用途に限定される');
ok(checkToken('password', 'password-reset'), '再設定トークンを消費できる');
ok(!checkToken('password', 'password-reset'), '使用済みの再設定トークンは無効になる');

subtest 'OAuth連携を解除して別の方法でログインできる' => sub {
  no warnings 'redefine';
  local *info = sub { die "success\n" };
  local *error = sub { die $_[0] };
  local $set::userfile = "$workdir/unlink-users.cgi";
  local $set::login_users = "$workdir/unlink-sessions.cgi";
  local $ENV{REQUEST_METHOD} = 'POST';
  open my $users, '>', $set::userfile or die $!;
  print $users "UnlinkUser<>$hash<>Fixture<><>1<>Account<>Google:1234,X:5678<>\n";
  print $users "OnlyGoogle<><>Fixture<><>1<>Account<>Google:4321<>\n";
  close $users or die $!;

  my $cookie = session_cookie(startLoginSession('UnlinkUser', 'Google', ''));
  local $ENV{HTTP_COOKIE} = $cookie;
  my $session = getLoginSession();
  local %::in = (mode => 'oauth-unlink', provider => 'Google',
               _token => accountActionToken($session, 'oauth-unlink:X'));
  do "$core_dir/lib/register.pl";
  like($@, qr/^403:/, '別のサービス用のトークンでは解除できない');
  $::in{_token} = accountActionToken($session, 'oauth-unlink:Google');
  my $header = '';
  {
    open my $output, '>', \$header or die $!;
    local *STDOUT = $output;
    do "$core_dir/lib/register.pl";
  }
  is($@, "success\n", '選択した連携を解除できる');
  like($header, qr/^Set-Cookie:/m, '操作中のCookieを失効させる');
  is(check(), 0, '解除前のログインは失効する');
  ok(!defined oauthUserId('Google', {id => '1234'}), '解除した外部IDでは元のアカウントにログインできない');
  is(oauthUserId('X', {id => '5678'}), 'UnlinkUser', '別サービスの連携を保持する');
  ok(getKey('UnlinkUser', $password), 'パスワードでも引き続きログインできる');
  my $new_session = {id => 'UnlinkUser', generation => (getLoginAccount('UnlinkUser'))[7]};
  is(oauthUserId('Google', {id => '1234'}, $new_session), 'UnlinkUser', '解除した外部IDを再連携できる');
  is(check(), 0, '再連携しても解除前のログインは失効したまま');
  eval { startLoginSession('UnlinkUser', 'Google', '', undef, $session->{generation}) };
  like($@, qr/^401:/, '解除前に確認した認証結果からセッションを発行できない');

  $ENV{HTTP_COOKIE} = session_cookie(startLoginSession('OnlyGoogle', 'Google', ''));
  $::in{_token} = accountActionToken(getLoginSession(), 'oauth-unlink:Google');
  do "$core_dir/lib/register.pl";
  like($@, qr/^409:/, '最後のログイン方法の解除を拒否する');
  is(check(), 'OnlyGoogle', '解除できなかったアカウントでログインを継続できる');
  {
    local @set::oauth_discord_login_servers = ('15');
    my $identities = {Google => '1', Discord => '2'};
    ok(!canUnlinkOAuthProvider('Google', $identities, 0, 'Google'), '所属を確認していないDiscordだけを残せない');
    ok(canUnlinkOAuthProvider('Google', $identities, 0, 'Discord'), 'Discordでログインしていれば所属制限のあるDiscordを残せる');
  }
};

done_testing;
