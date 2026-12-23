################# デフォルト設定：全体 #################
use strict;
use utf8;
use Errno ();

package set;

## ●管理パスワード
  our $masterkey = '';

## ●管理ユーザーID（共通設定で指定または予約）
  our $masterid = '';
  our @shared_master_ids = ();


## ●登録関係
 # 登録キー
  our $registerkey = '';
 # この設置先の追加予約ID
  our @reserved_registration_ids = ();
 # ユーザー一覧の未分類の数字IDがすべてパスワード登録由来と確認できた場合のみ有効にする
  our $legacy_numeric_ids_are_password_accounts = 0;
 # データ作成・編集にユーザー登録（ログイン状態）を必須にする
  our $user_reqd = 0;
 # シートのIDをランダムではなくユーザーID＋番号(001,002..)にする(キャラ以外はm001..やi001..になる)
  our $id_type = 0;


## ●OAuth2 でのログイン関係
 # パスワードログインの有効化。未指定の場合、旧形式のOAuth設定のみ使用しているときは無効
  our $password_login;
 # OAuth2 プロバイダー別設定。キーは Google、Discord、X。設定例は OAuthLogin.md を参照
  our %oauth_providers = ();
 # ログインリンクの内側に表示するHTML。サービス名をキーに指定する
  our %oauth_login_buttons = (
    Google => <<~'BUTTON',
      <span class="oauth-login-content" style="background:#fff;color:#1f1f1f;">
        <span class="oauth-login-logo" aria-hidden="true">
          <svg version="1.1" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" xmlns:xlink="http://www.w3.org/1999/xlink" style="display: block;">
            <path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"></path>
            <path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"></path>
            <path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"></path>
            <path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"></path>
            <path fill="none" d="M0 0h48v48H0z"></path>
          </svg>
        </span>
        <span>Googleでログイン</span>
      </span>
    BUTTON
    Discord => <<~'BUTTON',
      <span class="oauth-login-content" style="background:#5865f2;color:#e0e3ff;">
        <span class="oauth-login-logo" aria-hidden="true">
          <svg id="Discord-Logo" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 126.644 96"><defs><style>.cls-1{fill:#e0e3ff;}</style></defs><path id="Discord-Symbol-Blurple" class="cls-1" d="M81.15,0c-1.2376,2.1973-2.3489,4.4704-3.3591,6.794-9.5975-1.4396-19.3718-1.4396-28.9945,0-.985-2.3236-2.1216-4.5967-3.3591-6.794-9.0166,1.5407-17.8059,4.2431-26.1405,8.0568C2.779,32.5304-1.6914,56.3725.5312,79.8863c9.6732,7.1476,20.5083,12.603,32.0505,16.0884,2.6014-3.4854,4.8998-7.1981,6.8698-11.0623-3.738-1.3891-7.3497-3.1318-10.8098-5.1523.9092-.6567,1.7932-1.3386,2.6519-1.9953,20.281,9.547,43.7696,9.547,64.0758,0,.8587.7072,1.7427,1.3891,2.6519,1.9953-3.4601,2.0457-7.0718,3.7632-10.835,5.1776,1.97,3.8642,4.2683,7.5769,6.8698,11.0623,11.5419-3.4854,22.3769-8.9156,32.0509-16.0631,2.626-27.2771-4.496-50.9172-18.817-71.8548C98.9811,4.2684,90.1918,1.5659,81.1752.0505l-.0252-.0505ZM42.2802,65.4144c-6.2383,0-11.4159-5.6575-11.4159-12.6535s4.9755-12.6788,11.3907-12.6788,11.5169,5.708,11.4159,12.6788c-.101,6.9708-5.026,12.6535-11.3907,12.6535ZM84.3576,65.4144c-6.2637,0-11.3907-5.6575-11.3907-12.6535s4.9755-12.6788,11.3907-12.6788,11.4917,5.708,11.3906,12.6788c-.101,6.9708-5.026,12.6535-11.3906,12.6535Z"/></svg>
        </span>
        <span>Discordでログイン</span>
      </span>
    BUTTON
    X => <<~'BUTTON',
      <span class="oauth-login-content" style="background:#000;color:#fff;">
        <span class="oauth-login-logo" aria-hidden="true">
          <svg width="1200" height="1227" viewBox="0 0 1200 1227" fill="none" xmlns="http://www.w3.org/2000/svg">
          <path d="M714.163 519.284L1160.89 0H1055.03L667.137 450.887L357.328 0H0L468.492 681.821L0 1226.37H105.866L515.491 750.218L842.672 1226.37H1200L714.137 519.284H714.163ZM569.165 687.828L521.697 619.934L144.011 79.6944H306.615L611.412 515.685L658.88 583.579L1055.08 1150.3H892.476L569.165 687.854V687.828Z" fill="white"/>
          </svg>
        </span>
        <span>X(旧Twitter)でログイン</span>
      </span>
    BUTTON
  );

 # 以下は単一プロバイダー用の旧形式
  our $oauth_service = '';
 # OAuth2 で利用するサービスにユーザがログインするための URL
  our $oauth_login_url = '';
 # OAuth2 で利用するサービスから払い出される client_id
  our $oauth_client_id = '';
 # OAuth2 で利用するサービスから払い出される client_secret
  our $oauth_secret_id = '';
 # ゆとシート2 の URL のうち index.cgi を oauth.cgi に置換したもの
  our $oauth_redirect_url = '';
 # OAuth2 のスコープ
  our $oauth_scope = '';

 # OAuth で Discord を利用する場合のみ利用可能 ログインを許可する Discord のサーバ一覧。空リストの場合は制限しない
  our @oauth_discord_login_servers = ();


## ●画像関係
 # キャラクター画像のファイルサイズ上限(単位byte)
  our $image_maxsize = 1024 * 1024 * 1;
 # キャラクター画像の保存上限枚数
  our $image_maxcount = 3;

## ●削除関係
 # データを削除するとき、バックアップも削除 する=1 しない=0
  our $del_back = 0;


## ●一覧表示関係
 # キャラクター一覧を簡易表示にする
  our $simplelist = 0;
 # トップページのキャラクター最大表示数（1グループあたり／無制限=0）
  our $list_maxline = 0;
 # グループ個別表示時や検索結果表示時の1ページあたりの最大表示数（0で全部表示）
  our $pagemax = 0;


## ●保存時の送信モード
 # Base64にして送信するかどうか
 #（ロリポップなどでファイアウォールに引っ掛かる場合、「1」（=ON）にする）
  our $base64mode = 0;


## ●Cookie
 # Cookieの名前
  our $cookie = 'ytsheet2';


## ●sendmail
  our $sendmail = '/usr/sbin/sendmail'; # sendmailのパス
  our $admimail = 'noreply@yutorize.work'; # 管理者（システムメールの送信元）メールアドレス
  our $password_reset_url = ''; # 設置先の index.cgi のHTTPS URL。空欄時はOAuth設定またはCGIのサーバー情報から取得


## ●フォント
  our @googlefonts = (
    ['Kaisei Tokumin',700],
    ['Kaisei HarunoUmi',700],
    ['Kaisei Opti',  700],
    ['Kaisei Decol',  700],
    ['Hina Mincho',   'bold'],
    ['Yuji Syuku',    'bold'],
    ['Yuji Boku',     'bold'],
    ['Yuji Mai',      'bold'],
    ['Klee One',      'bold'],
    ['Zen Kurenaido', 'bold'],
    ['Zen Maru Gothic',700],
    ['Kiwi Maru',     'bold'],
    ['M PLUS Rounded 1c',700],
    ['Noto Sans JP',  700],
    ['Stick',         'normal'],
    ['RocknRoll One', 'normal'],
    ['Reggae One',    'normal'],
    ['Yusei Magic',   'normal'],
    ['Hachi Maru Pop','bold'],
    ['Mochiy Pop One','normal'],
    ['Potta One',     'normal'],
    ['Dela Gothic One','normal'],
    ['Rampart One',   'bold'],
    ['DotGothic16',   'normal'],
    ['WDXL Lubrifont JP N','normal'],
  );


## ●各種ファイルへのパス
  our $userfile    = $::core_dir . '/data/users.cgi';       # ユーザー一覧ファイル
  our $login_users = $::core_dir . '/data/login_users.cgi'; # ログイン情報保存ファイル
  our $tokenfile   = $::core_dir . '/data/token.cgi';       # 一時トークン保存ファイル
  
  our $lib_form     = $::core_dir . '/lib/form.pl';
  our $lib_info     = $::core_dir . '/lib/info.pl';
  our $lib_register = $::core_dir . '/lib/register.pl';
  our $lib_reminder = $::core_dir . '/lib/reminder.pl';
  our $lib_delete   = $::core_dir . '/lib/delete.pl';
  
  our $lib_others   = $::core_dir . '/lib/others.pl';
  
  our $lib_edit    = $::core_dir . '/lib/edit.pl'; # 編集画面
  our $lib_save    = $::core_dir . '/lib/save.pl'; # 保存処理
  our $lib_view    = $::core_dir . '/lib/view.pl'; # 閲覧画面
  our $lib_list    = $::core_dir . '/lib/list.pl'; # 一覧画面
  our $lib_palette = $::core_dir . '/lib/palette.pl'; # チャットパレット
  our $lib_json     = $::core_dir . '/lib/json.pl'; # JSON出力

  our $lib_admin_id_check = $::core_dir . '/lib/admin-id-check.pl'; # 管理者用ID重複チェック

## 共通設定を読み込み、設置先の設定で $masterid が上書きされる前に予約IDを確定する。
  my $shared_config = $::core_dir . '/config.cgi';
  if (lstat $shared_config) {
    require $shared_config;
  } elsif (!$!{ENOENT}) {
    die "共通設定ファイルを確認できませんでした ($shared_config): $!\n";
  }
  my %shared_master_ids = map { $_ => 1 } grep { defined $_ && length $_ } ($masterid, @shared_master_ids);

  sub isSharedMasterId {
    my ($id) = @_;
    return defined $id && exists $shared_master_ids{$id};
  }

1;
