use strict;
use warnings;
use utf8;
use Test::More;
use FindBin;

binmode Test::More->builder->output, ':encoding(UTF-8)';
binmode Test::More->builder->failure_output, ':encoding(UTF-8)';

our $core_dir = "$FindBin::Bin/../_core";
require "$core_dir/lib/dx3/data-other.pl";

my $records = data::dx3_other::recordList();
my %saved = data::dx3_other::upgrade({
  otherNum => 2,
  otherOrder => 'first,second',
  otherPageTitle => 'データ集',
  otherName => '既存の名称',
  dataName => '新形式の名称',
  otherEffect => '最初の効果',
  other2_otherName => '二番目の名称',
  other2_otherEffect => '二番目の効果',
  other2_otherDataNum => 1,
  other2_otherDataCustom => 1,
  other2_otherData1Label => '独自項目',
  other2_otherData1Value => '0',
});
is_deeply(\%saved, {
  otherNum => 2,
  otherOrder => 'first,second',
  otherPageTitle => 'データ集',
  dataName => '新形式の名称',
  note => '最初の効果',
  other2_dataName => '二番目の名称',
  other2_note => '二番目の効果',
  other2_dataNum => 1,
  other2_dataCustom => 1,
  other2_data1Label => '独自項目',
  other2_data1Value => '0',
}, '旧形式を変換し、新形式と重複するキーでは新形式の値を優先');
is($records->sheetName(\%saved), 'データ集', 'ページタイトルを保持');

$records->prepareForm(\%saved);
$saved{otherFormOrder} = '2,1';
is($records->normalizeForm(\%saved, requireLinkIds => 1), undef, '新形式のキーで並べ替えを保存');
is($saved{otherOrder}, 'second,first', 'リンクIDも表示順に移動');
is($saved{dataName}, '二番目の名称', '並べ替え後の先頭の名称');
is($saved{note}, '二番目の効果', '並べ替え後の先頭の効果');
is_deeply([data::dx3_other::rows(\%saved, '')], [{ LABEL => '独自項目', VALUE => '0' }], '自由記入の項目と値を保持');

my ($selected, $error) = $records->select(\%saved, 'first');
is($error, undef, '保存済みのリンクIDで個別表示');
is($selected->{dataName}, '新形式の名称', '個別表示するレコードの名称');
is($selected->{note}, '最初の効果', '個別表示するレコードの効果');

my @categories = data::dx3_other::categories();
ok(!(grep { $_ eq 'customize' } @categories), 'アイテムカスタマイズは大分類の選択肢から外れる');
my @subcategories = data::dx3_other::itemSubcategories();
ok((grep { $_ eq 'アイテムカスタマイズ' } @subcategories), 'アイテムカスタマイズは小分類で選択できる');
foreach my $category (qw/general unique special/){
  is_deeply(data::dx3_other::preset($category, 'アイテムカスタマイズ'),
    [qw/種別 必要経験点/], "${category}のアイテムカスタマイズの項目");
}
my %customization = data::dx3_other::upgrade({
  category => 'customize',
  subcategory => '武器',
  dataNum => 2,
  data1Label => '種別',
  data1Value => '射撃',
  data2Label => '必要経験点',
  data2Value => '5',
});
is($customization{category}, 'unique', '旧大分類をユニークアイテムに移行');
is($customization{subcategory}, 'アイテムカスタマイズ', '旧データの小分類を変更');
is_deeply([data::dx3_other::rows(\%customization, '')], [
  { LABEL => '種別', VALUE => '射撃' },
  { LABEL => '必要経験点', VALUE => '5' },
], '旧データの項目値を保持');

my $presetsByCategory = data::dx3_other::editorSchema()->{presets};
my @presets = map { values %$_ } values %$presetsByCategory;
my %labels = map { $_ => 1 } map { @$_ } @presets;
my @unmapped = sort grep { !data::dx3_other::fieldClass($_) } keys %labels;
is_deeply(\@unmapped, [], 'すべての標準ラベルに閲覧用のクラスがある');
is(data::dx3_other::fieldClass('独自項目'), undef, '独自ラベルにはクラスを付けない');

done_testing;
