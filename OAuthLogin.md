# 外部サービスでログインする設定

Google、X（Twitter）、Discordを利用できます。設定したサービスは、IDとパスワードによるログインと同じ画面に表示されます。1つのゆとシートアカウントに、パスワードと、各サービスの外部アカウントを1つずつ設定できます。

## 外部サービスでアカウントを作る

ログイン画面でGoogle、X、Discordのいずれかを選び、外部サービスで認証します。初回は、認証後に表示される登録画面で希望のゆとシートIDを入力してください。新規登録時のIDの条件は、パスワードで登録する場合も外部サービスで登録する場合も共通です。半角英数字1〜64文字で、「0」単体を除く未使用のIDを選んでください。後からパスワードを追加した場合も、このIDでログインします。

設置先で登録キー（`$registerkey`）が設定されている場合は、外部サービスで新規登録するときも入力してください。

## 同じアカウントで使えるログイン方法を追加する

1. シートやマイリストを使っているアカウントでログインし、メニューの「アカウント」を開きます。
2. 「ログイン方法」から、追加する外部サービスの連携ボタンを押して、そのサービスで認証します。外部サービスから作成したアカウントは「パスワードを設定」からパスワードも追加できます。
3. 次回からは、連携した外部サービスか、アカウント画面に表示されるIDとパスワードで、同じアカウントにログインできます。

未連携の外部アカウントを既存のゆとシートアカウントに追加する場合は、先に既存アカウントにログインし、アカウント画面から連携を始めてください。

ゆとシートのログインセッションが有効な間は、いつでも再ログインなしで外部サービスを連携できます。パスワードを追加する場合は、ログインから15分以内に操作してください。

## 外部サービスの連携を解除する

ログインから15分以内に「アカウント」→「ログイン方法」で、解除するサービスを選んでください。解除後に使えるログイン方法を1つ以上残す必要があります。所属制限のあるDiscordだけを残す場合は、その設置先で先にDiscordでログインしてください。解除が完了すると既存のセッションと発行済みのパスワード再設定URLが失効します。

## 基本設定

各サービスでウェブアプリケーション用のOAuth 2.0クライアントを作成します。コールバックURLには、設置先の `oauth.cgi` のURLを登録してください。以下の例のように同じコールバックURLを各サービスで使用できます。

`config.cgi` の `package set` 内に、使うサービスだけを設定します。`redirect_url` は各サービスに登録したコールバックURLと完全に一致させてください。

```perl
  our %oauth_providers = (
    Google => {
      client_id     => 'GoogleのクライアントID',
      client_secret => 'Googleのクライアントシークレット',
      redirect_url  => 'https://example.com/ytsheet2/sw2.5/oauth.cgi',
    },
    X => {
      client_id     => 'XのOAuth 2.0クライアントID',
      client_secret => 'XのOAuth 2.0クライアントシークレット',
      redirect_url  => 'https://example.com/ytsheet2/sw2.5/oauth.cgi',
    },
    Discord => {
      client_id     => 'DiscordのクライアントID',
      client_secret => 'Discordのクライアントシークレット',
      redirect_url  => 'https://example.com/ytsheet2/sw2.5/oauth.cgi',
    },
  );
```

この設定ではパスワードログインとユーザー登録が有効です。外部サービスのみに限定する場合は `our $password_login = 0;` を追加してください。

Windows版Perlでログインやパスワード再設定を使う場合は、同じPerl環境に `Win32::API` 0.84以上を導入してください。認証用の乱数をWindowsのシステムAPIから取得するために使います。

HTTPSをリバースプロキシで終端する場合は、HTTPSリクエストのCGI環境変数 `HTTPS` を `on` に設定すると、ログインCookieに `Secure` が付きます。

### ログインボタンの画像とSVG

`_core/config.cgi` または設置先の `config.cgi` の `package set` に `%oauth_login_buttons` を設定できます。認証が有効なサービスは、従来どおり `%oauth_providers` または旧形式のOAuth設定で決まります。

```perl
  our %oauth_login_buttons = (
    Google => {
      label        => 'Googleでログイン',
      button_image => '/assets/google-sign-in-ja.png',
    },
    X => {
      logo => '/assets/x-logo.svg',
    },
    Discord => {
      svg => <<'DISCORD_SVG',
<!-- ここを公式ロゴの <svg> … </svg> に置き換えてください -->
DISCORD_SVG
    },
  );
```

- `button_image` はボタン全体の画像です。`label` を画像の代替テキストに使います。
- `svg` はラベルと一緒に表示するインラインSVGです。管理者が確認したSVGを `<svg>` 要素ごと貼り付けてください。設定したマークアップはそのままページに埋め込まれます。
- `logo` はラベルと一緒に表示するロゴ画像です。PNGなどの画像ファイルやSVGファイルを指定できます。相対URLはログイン画面を基準に解決されます。

同じサービスに複数指定した場合は `button_image`、`svg`、`logo` の順で優先されます。画像を設定しない場合もテキストのボタンが表示されます。`label` を省略すると「Googleでログイン」のような既定の文言を使います。共通設定から特定のサービスだけを差し替える場合は、設置先で `our %oauth_login_buttons;` を宣言し、`$oauth_login_buttons{Google}` のように対象の項目を設定してください。

各サービスの公式素材と利用条件に従ってください。Googleはロゴに加え、ボタン全体の文言や配色、余白にも規定があります。[Google のブランドガイド](https://developers.google.com/identity/branding-guidelines?hl=ja)・[X Brand Toolkit](https://about.x.com/en/who-we-are/brand-toolkit)・[Discord Branding](https://discord.com/branding)

### 管理者IDの登録

共通設定を使う場合は、`_core/config.cgi.default` を `_core/config.cgi` にリネームしてください。すでに `_core/config.cgi` がある場合は、そのファイルを編集してください。この共通設定は、各設置先の `index.cgi` と `oauth.cgi` が、その設置先の `config.cgi` より先に読み込みます。

すべての設置先で同じ管理者を使う場合は、既存の管理者アカウントの所有者を確認し、共通設定の `$masterid` にそのIDを指定します。

```perl
package set;
our $masterid = 'AdminAccount';
1;
```

各設置先の `config.cgi` に既存の `$masterid` の行があれば、共通設定を継承する設置先では空欄の設定も含めて削除またはコメントアウトします。既存の `.admins.cgi` に記載していたIDは共通設定へ移します。

設置先ごとに異なる管理者を使う場合は、共通設定の `@shared_master_ids` に `qw(AdminA AdminB)` のように対象のIDを記載し、各設置先の `config.cgi` で `our $masterid = 'AdminA';` のように指定します。共通設定の `$masterid` と `@shared_master_ids` に記載したIDは、パスワードとOAuthの両方の新規登録で予約されます。各設置先では、予約済みのIDのうち、その設置先で有効な `$masterid` に一致するアカウントに管理権限が付きます。設置先で明示的に `our $masterid = '';` を設定すると、その設置先のユーザーIDによる管理権限は無効になります。

同じユーザー一覧を使う設置先は、すべて同じ共通設定を読み込むようにしてください。設置先の `$masterid` が共通設定に含まれていない場合、そのIDでの管理権限は無効になり、管理者用のIDチェック画面に設定エラーが表示されます。`_core/config.cgi` に対するWebからの直接アクセスは拒否してください。

### パスワード再設定メールのURL

再設定URLの指定は任意です。設定済みのOAuthサービスが同じHTTPSの `oauth.cgi` をコールバック先に使っている場合は、同じディレクトリの `index.cgi` が再設定先になります。それ以外の場合は、WebサーバーがCGIに渡す `SERVER_NAME`、`SERVER_PORT`、`SCRIPT_NAME`、`HTTPS` からURLを組み立てます。

リバースプロキシなどでこの情報が公開URLと異なる場合は、`config.cgi` に公開側のHTTPS URLを指定してください。明示したURLが優先されます。ApacheでCGIのホスト名を使用する場合は、公開ホスト名を `ServerName` に指定し、`UseCanonicalName On` を設定してください。

```perl
  our $password_reset_url = 'https://example.com/ytsheet2/sw2.5/index.cgi';
```

## サービスごとの設定

- **Google** ではウェブアプリケーション用のOAuthクライアントIDを作成し、「承認済みのリダイレクト URI」にコールバックURLを登録します。既定のスコープは `https://www.googleapis.com/auth/userinfo.profile` と `https://www.googleapis.com/auth/userinfo.email` です。[Google Cloud Console](https://console.cloud.google.com/apis/credentials)
- **X** ではユーザー認証設定で、OAuth 2.0 の機密クライアントにあたる「Web App, Automated App or Bot」を選びます。読み取り権限を付与してコールバックURLを登録してください。既定のスコープは `tweet.read` と `users.read` です。[X Developer Console](https://console.x.com/)
- **Discord** ではアプリケーションを作成し、OAuth2の「Redirects」にコールバックURLを登録します。既定のスコープは `identify`、`email`、`guilds` です。[Discord Developer Portal](https://discord.com/developers/applications)

スコープを変更する場合は、対象サービスの設定に、空白区切りで `scope => '...'` を追加してください。認可画面のURLはゆとシートが生成します。

## Discordのサーバー所属でログインを制限する

Discordログインを指定したサーバーのメンバーに限定するには、`config.cgi` にサーバーIDを追加します。

```perl
  our @oauth_discord_login_servers = ('463088353794064384', '302452071993442307');
```

指定したサーバーのいずれかに所属しているメンバーがDiscordでログインできます。この条件はDiscordログインに適用されます。データの作成・編集を指定サーバーのメンバーのみに許可するには、Discordだけを設定し、`our $password_login = 0;` と `our $user_reqd = 1;` を追加してください。

Cookieとログイン情報を複数の設置先で共有する場合も、各設置先の設定でセッションを確認します。サーバー所属の制限がある設置先では、その設定で許可されているサーバーの所属をDiscordログイン時に確認したセッションが必要です。

## 旧設定から移行する

`$oauth_service`、`$oauth_client_id`、`$oauth_secret_id`、`$oauth_redirect_url` を使う従来の単一サービス設定も読み込めます。旧設定だけを使う場合、既定では従来どおり外部サービス専用です。パスワードログインを併用するには `our $password_login = 1;` を設定します。複数の外部サービスを使う場合は `%oauth_providers` に切り替えてください。このハッシュを設定すると、認証サービスにはハッシュ内の設定が使われます。

旧形式のOAuthアカウントがある場合は、このバージョンで外部ログインを使い始める前に、ユーザー一覧（`$userfile`、既定は `_core/data/users.cgi`）をバックアップし、認証元を確認できたアカウントの行を更新してください。同じユーザー一覧を共有する設置先では、この変更がすべての設置先に反映されます。

- 対象アカウントのユーザーID、名前、メールアドレス、登録日時をそのまま残します。
- 2番目のパスワードハッシュ欄を空にし、登録日時の後の欄にサービス名（`Google`、`Discord`、`X`）を入れます。各欄の区切りは `<>` です。

```text
12345<><>表示名<>example@example.com<>1700000000<>Google<>
```

この例では、GoogleのユーザーIDが `12345` の利用者が従来のゆとシートのアカウントとしてログインし、既存のシートを編集できます。認証元の記載がない場合は、外部サービスでの認証後に新規登録画面が表示されます。

認証元の記載がない数字のみのIDでパスワードを使っていた利用者は、従来のパスワードで一度ログインすると、認証元に `Password` が記録され、パスワード再設定が使えるようになります。管理者も、パスワードで登録されたことを確認できたIDに `Password` を記録できます。その場合はパスワードハッシュを残してください。

パスワード専用の設置先で、共有先も含めたユーザー一覧の未分類の数字のみのIDがすべてパスワード登録で作られたと確認できる場合は、`our $legacy_numeric_ids_are_password_accounts = 1;` を設定すると、それらのIDでもパスワード再設定ができます。再設定が完了したアカウントには `Password` が記録されます。

更新前のログインセッションは失効します。利用者は更新後に一度ログインし直してください。更新前に発行されたパスワード再設定URLは、更新後に再発行してください。

パスワードを変更または再設定すると、そのアカウントの過去のログインセッションと発行済みの再設定URLが失効します。連携した方法でログインし直すと、同じアカウントを利用できます。メールアドレスを変更した場合も、発行済みの再設定URLは失効します。
