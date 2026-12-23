################## PLデータ保存 ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";

my $mode = $::in{mode};

if($mode eq 'register' || $mode eq 'option' || $mode eq 'passadd'){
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

  appendFile($set::userfile, sub {
    my ($WRITE) = @_;
    my $id_error = registrationIdError($::in{id});
    error("400:$id_error") if $id_error;
    open my $READ, '<', $set::userfile or error('500:ユーザー一覧を開けませんでした。');
    while (my $line = <$READ>){
      if(index($line, "$::in{id}<>") == 0){ error('そのIDは使用されています。'); }
    }
    close($READ);
    print $WRITE $::in{id}."<>".$hash."<>".decode('utf8', $::in{name})."<>".$::in{mail}."<>".time."<>Password<>\n";
  });
  
  if($set::player_dir){
    if (!-d $set::player_dir.$::in{id}){ mkdir $set::player_dir.$::in{id}; }
    sysopen (my $FH, $set::player_dir.$::in{id}.'/data.cgi', O_WRONLY | O_APPEND | O_CREAT);
      print $FH "id<>".$::in{id}."\n";
      print $FH "name<>".decode('utf8',$::in{name})."\n";
    close ($FH);
  }

  logIn($::in{id},$::in{password});
}
elsif($mode eq 'option'){
  my $session = requireAccountAction($::in{_token}, 'account-info');
  my $LOGIN_ID = $session->{id};
  my $mail = decode('utf8', $::in{mail} // '');

  overwriteFile($set::userfile, sub {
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
  });
  
  our $set_message = '変更を保存しました。';
  require $set::lib_form;
}
elsif($mode eq 'passchange' || $mode eq 'passadd'){
  my $add = $mode eq 'passadd';
  my $session = requireAccountAction($::in{_token}, $mode);
  my $LOGIN_ID = $session->{id};
  if ($add && !isRecentLogin($session)) {
    error('403:ログインし直してから、パスワードを設定してください。');
  }
  my $new_password = $::in{new_password} // '';
  if($new_password ne ($::in{new_password_confirm} // '')){ error('パスワードの確認入力が一致しません。'); }
  if(!$add && !length($::in{password} // '')){ error('パスワードが入力されていません。'); }
  if($new_password eq ''){ error('新しいパスワードが入力されていません。'); }
  if($new_password =~ /[^0-9A-Za-z\.\-\/]/){ error('パスワードに使える文字は、半角の英数字とピリオド、ハイフン、スラッシュだけです。'); }

  overwriteFile($set::userfile, sub {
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
      my $has_password = userHasPassword($data[1], $data[5]);
      if($add){
        return '409:パスワードはすでに設定されています。' if $has_password;
        my $identities = accountOAuthIdentities($data[0], $data[5], $data[6]);
        setAccountIdentities(\@data, $identities);
        $data[3] = decode('utf8', $::in{mail} // '');
      }
      else {
        return '401:パスワードが間違っています。'
          unless $has_password && verifyCrypt($::in{password}, $data[1]);
        $data[5] = 'Password' unless ($data[5] // '') =~ /\S/;
        $data[7] = secureRandomHex(16);
      }
      $data[1] = encrypt($new_password);
      print $WRITE loginAccountLine(\@data);
      $updated = 1;
    }
    return $updated ? undef : '401:アカウントを確認できませんでした。';
  });

  if (!$add) {
    print setCookie($set::cookie, '', '', '-1d');
    info('変更完了','パスワードを変更しました。ログインし直してください。');
  }
  our $set_message = 'パスワードを設定しました。';
  require $set::lib_form;
}
elsif($mode eq 'delete-account'){
  my $session = requireAccountAction($::in{_token}, 'delete-account');
  my $LOGIN_ID = $session->{id};

  unless(getKey($LOGIN_ID, $::in{password})){ error('401:ログイン状態でないか、パスワードが間違っています。') }

  overwriteFile($set::userfile, sub {
    my ($READ, $WRITE) = @_;
    foreach (<$READ>){
      if(index($_, "$LOGIN_ID<") == 0){
        my @data = split(/<>/, $_ =~ s/\r?\n\z//r, -1);
        return '401:ログインし直してください。'
          if $data[1] eq 'DELETED' || ($data[7] // '') ne $session->{generation};
        print $WRITE "$LOGIN_ID<>DELETED<><><>\n";
      }
      else {
        print $WRITE $_;
      }
    }
  });

  endLoginSessions($LOGIN_ID);
  print setCookie($set::cookie, '', '', '-1d');
  info('アカウントの削除が完了しました');
}


1;
