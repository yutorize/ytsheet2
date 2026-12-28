################# 設定の読み込み #################
use strict;
use utf8;
use Errno ();

package set;

our ($masterid, @shared_master_ids);

# 共通設定を読み込み、設置先の設定で $masterid が上書きされる前に予約IDを確定する。
my $sharedConfig = $::core_dir . '/config.cgi';
if (lstat $sharedConfig) {
  require $sharedConfig;
} elsif (!$!{ENOENT}) {
  die "共通設定ファイルを確認できませんでした ($sharedConfig): $!\n";
}
my %sharedMasterIds = map { $_ => 1 } grep { defined $_ && length $_ } ($masterid, @shared_master_ids);

sub isSharedMasterId {
  my ($id) = @_;
  return defined $id && exists $sharedMasterIds{$id};
}

package main;

require './config.cgi';

1;
