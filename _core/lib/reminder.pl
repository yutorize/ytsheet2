################### リマインダ ###################
use strict;
#use warnings;
use utf8;
use open ":utf8";


if($::in{mail}){
  open (my $READ, '<', $set::userfile) or error('500:ユーザー一覧のオープンに失敗しました。//reminder'.__LINE__);
  my @list = <$READ>;
  close($READ);

  my @hit_id;
  foreach(@list){
    my($id, $hash, undef, $mail, undef, $provider) = split /<>/, $_;
    # ID通知は認証元が未記録の旧形式にも対応する。
    if(lc($mail) eq lc($::in{mail}) && userHasPassword($hash, $provider)){
      push(@hit_id, $id);
    }
  }
  if(!@hit_id){ error('入力したメールアドレスは登録されていません。'); }

  sendmail($::in{mail}, $set::title." : ID-Reminder", "このメールアドレスで登録されているIDは\n".join("\n",@hit_id)."\nです。")
    or error('500:メールを送信できませんでした。設置先の管理者にお問い合わせください。');

  info('送信完了','入力されたメールアドレスにIDを送信しました。');
}
elsif($::in{id}){
  my @account = getLoginAccount($::in{id});
  my ($id, $hash, undef, $in_mail, undef, $provider) = @account;
  if(!$in_mail || !canResetPassword($id, $hash, $provider)){
    error('存在しないIDか、メールアドレスが設定されていないIDです。');
  }

  my $reset_url = passwordResetUrl()
    or error('500:パスワード再設定URLの設定を管理者に確認してください。');

  my $token = $id.'-'.secureRandomHex(32);
  my $scope = passwordResetScope(\@account);
  storeToken($token, time + 3600, $scope);
  $reset_url->query_form(mode => 'reset', code => $token);

  if (!sendmail($in_mail, $set::title." : PasswordReset", "パスワードを再設定します。\n下記のURLにアクセスしてください。\n\n".$reset_url->as_string."\n\nパスワードを再設定したくない場合、このメッセージは無視してください。")) {
    checkToken($token, $scope);
    error('500:メールを送信できませんでした。設置先の管理者にお問い合わせください。');
  }

  info('送信完了','登録されたメールアドレスにパスワードリセット用URLを送信しました。');
}
elsif($::in{password}){
  my $code = $::in{code} // '';
  my ($id) = $code =~ /\A(.+)-[0-9a-f]{64}\z/;
  my $expired = '400:再設定URLが無効です。新しいURLを発行してください。';
  error($expired) unless defined $id;

  if($::in{password} ne $::in{password_confirm}){ error('パスワードの確認入力が一致しません'); }
  if ($::in{password} eq ''){ error('パスワードが入力されていません'); }
  else {
    if ($::in{password} =~ /[^0-9A-Za-z\.\-\/]/) { error('パスワードに使える文字は、半角の英数字とピリオド、ハイフン、スラッシュだけです'); }
  }
  
  overwriteFile(userFilePathForWrite(), sub {
    my ($READ, $WRITE) = @_;
    my $updated;
    while (my $line = <$READ>){
      if(index($line, "$id<>") != 0){
        print $WRITE $line;
        next;
      }
      my @account = split(/<>/, $line =~ s/\r?\n\z//r, -1);
      return $expired unless !$updated && $account[3] && canResetPassword($id, $account[1], $account[5])
        && checkToken($code, passwordResetScope(\@account));
      $account[5] = 'Password' unless ($account[5] // '') =~ /\S/;
      $account[1] = encrypt($::in{password});
      $account[7] = secureRandomHex(16);
      print $WRITE loginAccountLine(\@account);
      $updated = 1;
    }
    return $updated ? undef : $expired;
  }, 0600);

  my ($cookie_id) = getCookie();
  print setCookie($set::cookie, '', '', '-1d') if defined $cookie_id && $cookie_id eq $id;
  info('再設定完了','パスワードを再設定しました。新しいパスワードでログインしてください。');
}

1;
