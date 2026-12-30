################## PLデータ保存 ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";

my $mode = $::in{mode};

if($mode eq 'register' || $mode eq 'option'){
  if(grep { defined $_ && /<>|[\r\n\0]/ } @::in{qw(name mail)}){
    error('名前とメールアドレスに改行や「<>」は使えません。');
  }
}

if($mode eq 'register'){
  my $id_error = registrationIdError($::in{id});
  if($id_error){ error("400:$id_error"); }
  if(!checkToken($::in{_token})){ error('セッションの有効期限が切れたか、二重投稿です'); }

  my $key_error = registrationKeyError($::in{registerkey});
  error($key_error) if $key_error;
  if($::in{password} ne $::in{password_confirm}){ error('パスワードの確認入力が一致しません。'); }
  if ($::in{password} eq ''){ error('パスワードが入力されていません。'); }
  else {
    if ($::in{password} =~ /[^0-9A-Za-z\.\-\/]/) { error('パスワードに使える文字は、半角の英数字とピリオド、ハイフン、スラッシュだけです。'); }
  }

  my $hash = encrypt($::in{password});

  appendFile(userFilePathForWrite(), sub {
    my ($WRITE) = @_;
    my $id_error = registrationIdError($::in{id});
    error("400:$id_error") if $id_error;
    open my $READ, '<', $set::userfile or error('500:ユーザー一覧を開けませんでした。');
    while (my $line = <$READ>){
      if(index($line, "$::in{id}<>") == 0){ error('そのIDは使用されています。'); }
    }
    close($READ);
    print $WRITE loginAccountLine([$::in{id}, $hash, decode('utf8', $::in{name}), $::in{mail}, time, 'Password']);
  }, 0600);
  
  if($set::player_dir){
    if (!-d $set::player_dir.$::in{id}){ mkdir $set::player_dir.$::in{id}; }
    sysopen (my $FH, $set::player_dir.$::in{id}.'/data.cgi', O_WRONLY | O_APPEND | O_CREAT);
      print $FH "id<>".$::in{id}."\n";
      print $FH "name<>".decode('utf8',$::in{name})."\n";
    close ($FH);
  }

  logIn($::in{id},$::in{password});
}
elsif($mode eq 'supporter'){
  supporterLoginError('支援者キーを登録するにはログインが必要です。') unless check();
  error('403:支援者キーの登録は無効です。') unless %set::supporterKeys;

  local $::supporterMessage;
  if (($ENV{REQUEST_METHOD} // '') eq 'POST') {
    my $session = requireAccountAction($::in{_token}, 'supporter',
      '<a href="./?mode=supporter">支援者キーの登録ページ</a>を開き直してから操作してください。');
    my $rawKey = delete $::in{supporterKey} // '';
    my $key = eval { decode('UTF-8', $rawKey, Encode::FB_CROAK) };
    my $supporterId = getSupporterId($key);

    $::supporterMessage = defined $supporterId
      ? registerSupporter($session, $supporterId)
      : '支援者キーが正しくないか、有効期間外です。';
  }
  require $set::lib_form;
}
elsif($mode eq 'option'){
  my $session = requireAccountAction($::in{_token}, 'account-info');
  my $LOGIN_ID = $session->{id};
  my $mail = decode('utf8', $::in{mail} // '');

  overwriteFile(userFilePathForWrite(), sub {
    my ($READ, $WRITE) = @_;
    my $updated;
    foreach (<$READ>){
      if(index($_, "$LOGIN_ID<>") == 0){
        my @data = split(/<>/, $_ =~ s/\r?\n\z//r, -1);
        return '401:ログインし直してください。'
          if $data[1] eq 'DELETED' || ($data[7] // '') ne $session->{generation};
        if ($data[3] ne $mail) {
          return '403:ログインし直してから、メールアドレスを変更してください。'
            if userHasPassword($data[1], $data[5]) && !isRecentLogin($session);
          $data[8] = secureRandomHex(16);
        }
        $data[2] = decode('utf8', $::in{name});
        $data[3] = $mail;
        print $WRITE loginAccountLine(\@data);
        $updated = 1;
      }
      else {
        print $WRITE $_;
      }
    }
    return $updated ? undef : '401:アカウントを確認できませんでした。';
  }, 0600);
  
  our $set_message = '変更を保存しました。';
  require $set::lib_form;
}
elsif($mode eq 'passchange'){
  my $session = requireAccountAction($::in{_token}, 'passchange');
  my $LOGIN_ID = $session->{id};
  my $newPassword = $::in{new_password} // '';
  if($newPassword ne ($::in{new_password_confirm} // '')){ error('パスワードの確認入力が一致しません。'); }
  if(!length($::in{password} // '')){ error('パスワードが入力されていません。'); }
  if($newPassword eq ''){ error('新しいパスワードが入力されていません。'); }
  if($newPassword =~ /[^0-9A-Za-z\.\-\/]/){ error('パスワードに使える文字は、半角の英数字とピリオド、ハイフン、スラッシュだけです。'); }

  my $newHash = encrypt($newPassword);

  updateAccountAndRevokeSessions($LOGIN_ID, sub {
    my ($READ, $WRITE) = @_;
    my $updated;
    while (my $line = <$READ>){
      if(index($line, "$LOGIN_ID<>") != 0){
        print $WRITE $line;
        next;
      }
      my @data = split(/<>/, $line =~ s/\r?\n\z//r, -1);
      return '401:ログインし直してください。'
        if $data[1] eq 'DELETED' || ($data[7] // '') ne $session->{generation};
      return '401:パスワードが間違っています。'
        unless userHasPassword($data[1], $data[5]) && verifyCrypt($::in{password}, $data[1]);
      $data[5] = 'Password' unless ($data[5] // '') =~ /\S/;
      $data[7] = secureRandomHex(16);
      $data[1] = $newHash;
      print $WRITE loginAccountLine(\@data);
      $updated = 1;
    }
    return $updated ? undef : '401:アカウントを確認できませんでした。';
  });

  print setCookie($set::cookie, '', '', '-1d');
  info('変更完了','パスワードを変更しました。ログインし直してください。');
}
elsif($mode eq 'delete-account'){
  my $session = requireAccountAction($::in{_token}, 'delete-account');
  deleteLoginAccount($session, sub {
    my ($account) = @_;
    return '401:ログイン状態でないか、パスワードが間違っています。'
      unless userHasPassword($account->[1], $account->[5]) && verifyCrypt($::in{password}, $account->[1]);
    return;
  });
}

sub supporterLoginError {
  my ($message) = @_;
  error(<<~HTML);
    401:$message
    <br><a href="./?mode=login" target="_blank" rel="noopener noreferrer">ログインページを開く（新しいタブ）</a>
    <br>ログイン後、このタブに戻って<a href="./?mode=supporter">支援者キーの登録ページを開いてください</a>。
    HTML
}

# セッション発行・認証情報変更と同じ順序でロックし、待機中のログアウトや更新も反映する。
sub registerSupporter {
  my ($session, $supporterId) = @_;
  my $id = $session->{id};
  my $userPath = userFilePathForWrite();
  my $message;
  withLock($set::login_users, sub {
    withLock($userPath, sub {
      undef $::loginSessionCache;
      my $current = getLoginSession()
        or supporterLoginError('ログインし直してください。');
      my @account = getLoginAccount($id);
      if (!@account || $account[1] eq 'DELETED' || ($account[7] // '') ne $current->{generation}) {
        supporterLoginError(<<~'HTML');
          ログイン情報を確認できませんでした。<br>
          いったん<a href="./?mode=logout" target="_blank" rel="noopener noreferrer">ログアウト（新しいタブ）</a>してから、ログインし直してください。
          HTML
      }

      my $today = getSupporterDate();
      my $next = getSupporterInfo($supporterId, $today) or error('400:支援者キーの有効期間外です。');
      my $previous = getSupporterInfo($account[9], $today);
      my $keepCurrent = $previous && $previous->{supporterUntil} ge $next->{supporterUntil};

      # 期限が延びる場合のみ有効な資格を上書きする。
      if (!$keepCurrent) {
        $account[9] = $supporterId;
        my $failure = saveLockedSupporterAccount($userPath, \@account);
        error($failure) if $failure;
      }

      # 別のキーで再試行した場合も、アカウントに保存された資格を全端末に反映する。
      my $synced = syncLockedSupporterSessions($current, $account[9]);
      if (!$keepCurrent) {
        $message = $previous ? '支援者特典の有効期限を延長しました。' : '支援者キーを登録しました。';
      }
      elsif ($account[9] eq $supporterId) {
        $message = $synced ? 'ログイン中の端末に支援者特典を反映しました。' : 'この支援者キーは登録済みです。';
      }
      else {
        $message = '現在の有効期限と同じか、それより短いため、支援者キーを変更しませんでした。';
        $message .= '登録済みの支援者特典をログイン中の端末に反映しました。' if $synced;
      }
    });
  });
  return $message;
}

sub saveLockedSupporterAccount {
  my ($userPath, $account) = @_;
  my $id = $account->[0];
  return overwriteLockedFile($userPath, sub {
    my ($read, $write) = @_;
    my $updated;
    while (my $line = <$read>) {
      if (index($line, "$id<>") == 0) {
        return '409:アカウントを一意に確認できませんでした。' if $updated;
        $line = loginAccountLine($account);
        $updated = 1;
      }
      print $write $line or return '500:ユーザー情報を保存できませんでした。';
    }
    return '500:ユーザー情報を読み込めませんでした。' if $read->error || !$updated;
    return;
  }, 0600);
}

1;
