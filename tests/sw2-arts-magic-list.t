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
require "$core_dir/lib/sw2/calc-arts.pl";

sub setUpdatatLineImage { return ''; }

sub list_levels {
  my %data = (magicClass => '真語魔法', @_);
  my (undef, undef, @levels) = splitMagicListSubcategory(magicListSubcategory(\%data));
  return \@levels;
}

my %multiple = (
  magicNum => 3,
  magicLevel => '10 ～ 15',
  magic2_magicLevel => '20',
  magic3_magicLevel => 'あいうえおかきく',
);
is_deeply(list_levels(%multiple), ['10～20', 'あいうえおか..'], '範囲を先に集計し、自由記入を短縮する');
is_deeply(list_levels(%multiple, forbidden => 'all'), ['10～20'], '秘匿時にも数値範囲を集計する');
is_deeply(list_levels(%multiple, magic3_magicLevel => '入門程度&lt;&gt;'), ['10～20', '入門程度&lt;&gt;'], '集計後の自由記入も文字参照を1文字ずつ数える');
is_deeply(list_levels(magicLevel => '１０ ～ １５'), ['１０ ～ １５'], '単体の範囲は入力時の表記を保持する');
is_deeply(
  list_levels(magicNum => 2, magicLevel => '099999999999999999999', magic2_magicLevel => '100000000000000000000'),
  ['99999999999999999999～100000000000000000000'],
  '桁数の多い数値も丸めずに範囲を集計する',
);

sub list_names {
  my %data = @_;
  dataCalc(\%data);
  my $field = (split /<>/, $updatedLine)[4];
  return [splitRecordListNames($field)];
}

my $records = magicRecordList();
my $longName = '術' x 108;
my %magics = (
  category => 'magic',
  magicClass => '真語魔法',
  magicNum => 102,
  magicName => $longName.'甲',
  magic2_magicName => $longName.'乙',
  map { ($records->prefix($_).'magicName') => "魔法${_}の検索用名称" } 3 .. 102,
);
my @expected = ($longName.'..', map { "魔法${_}の検索用名称" } 3 .. 101);
is_deeply(list_names(%magics), [undef, @expected], '魔法も重複を除いた先頭100件を一覧に格納する');
my $longTitle = '題' x 108;
is_deeply(list_names(%magics, magicPageTitle => $longTitle.'末'), [$longTitle.'..', @expected], '魔法のページタイトルも短縮して別枠に格納する');
is_deeply(
  list_names(%magics, magicPageTitle => '表題', magic2_magicName => '　<br>　'),
  ['表題', @expected],
  '整形後に空欄になった魔法名は100件枠に含めない',
);
is_deeply(list_names(%magics, magicPageTitle => '表題', forbidden => 'all'), ['表題'], '秘匿された魔法の名称は格納しない');

my $godName = 'アリア“第三”世';
my $manualAka = '“'.('別' x 110).'”';
is_deeply(
  list_names(category => 'god', godName => $manualAka.$godName),
  [undef, $godName],
  '異名欄が空でも神格名の先頭の異名を外す',
);
is_deeply(
  list_names(category => 'god', godAka => '騎士“青”'.('別' x 110), godName => '“第二”'.$godName),
  [undef, $godName],
  '異名欄と神格名の先頭に入力した異名を外す',
);
is_deeply(
  list_names(category => 'god', godAka => '第一', godName => '“第二”'.$godName),
  [undef, '“第一”“第二”'.$godName],
  '上限内では異名欄と神格名の表記を残す',
);

done_testing;
