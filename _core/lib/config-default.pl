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
 # 外部ログインの連携を追加できるログイン後の秒数。0で時間制限を無効化
  our $oauth_link_max_age = 900;
 # OAuth2 プロバイダー別設定。キーは Google、Discord、X。設定例は OAuthLogin.md を参照
  our %oauth_providers = ();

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
