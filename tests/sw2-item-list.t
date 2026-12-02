use strict;
use warnings;
use utf8;
use Test::More;
use FindBin;

binmode Test::More->builder->output, ':encoding(UTF-8)';
binmode Test::More->builder->failure_output, ':encoding(UTF-8)';
plan skip_all => 'CGI::Cookie is required' unless eval { require CGI::Cookie; 1 };

our $core_dir = "$FindBin::Bin/../_core";
our $mode_save = 1;
our $updatedLine;
require "$core_dir/lib/subroutine.pl";
require "$core_dir/lib/sw2/subroutine-sw2.pl";
require "$core_dir/lib/sw2/calc-item.pl";

sub setUpdatatLineImage { return ''; }

sub list_names {
  my %data = @_;
  dataCalc(\%data);
  my $field = (split /<>/, $updatedLine)[4];
  return [splitRecordListNames($field)];
}

my $records = itemRecordList();
my $longName = '長' x 108;
my %items = (
  itemNum => 102,
  itemName => $longName.'甲',
  item2_itemName => $longName.'乙',
  map { ($records->prefix($_).'itemName') => "品$_" } 3 .. 102,
);
my @expected = ($longName.'..', map { "品$_" } 3 .. 101);

is_deeply(list_names(%items), [undef, @expected], '重複を除いた先頭100件を一覧に格納する');
is_deeply(list_names(%items, item2_itemName => ''), [undef, @expected], '途中の空欄はアイテム名の100件枠に含めない');
is_deeply(list_names(%items, itemName => ''), [undef, '', @expected], '先頭の表示名が空欄でも検索用の名称を100件収録する');
my $longTitle = '題' x 108;
is_deeply(list_names(%items, pageTitle => $longTitle.'末'), [$longTitle.'..', @expected], 'ページタイトルも短縮して別枠に格納する');
is_deeply(list_names(%items, pageTitle => '表題', forbidden => 'all'), ['表題'], '秘匿されたアイテム名は格納しない');

done_testing;
