################## その他データ定義 ##################
use strict;
use utf8;

package data::ar2e_other;

require $::core_dir . '/lib/data-other.pl';

my @categories = (
  [item   => 'アイテム'],
  [skill  => 'スキル'],
  [guild  => 'ギルドサポート'],
  [trap   => 'トラップ'],
  [object => 'オブジェクト'],
  [misc   => 'その他'],
);
my %categoryNames = map { @$_ } @categories;
my @itemSubcategories = qw/武器 盾 防具 装身具 その他/;

my %itemPresets = (
  '武器' => [qw/種別 レベル 重量 命中修正 攻撃力 行動修正 射程 装備部位 価格 鑑定値/],
  '盾' => [qw/種別 レベル 重量 物理防御力 魔法防御力 行動修正 装備部位 価格 鑑定値 クラス制限/],
  '防具' => [qw/種別 レベル 重量 回避修正 物理防御力 魔法防御力 行動修正 装備部位 価格 鑑定値 クラス制限/],
  '装身具' => [qw/種別 レベル 重量 価格 鑑定値/],
  'その他' => [qw/種別 レベル 重量 価格 鑑定値/],
);
my %presets = (
  skill  => [qw/タイミング 判定 対象 射程 コスト ＳＬ上限 使用条件/],
  guild  => [qw/タイミング レベル 重複 使用条件/],
  trap   => [qw/種別 構造 レベル カスタマイズ 条件 探知値 解除値 対象 射程/],
  object => [qw/種別 構造 レベル カスタマイズ/],
  misc   => [],
);
my %noteHeadings = (
  ''   => '効果',
  misc => '解説や効果',
);

my %valueLists = (
  'タイミング' => 'list-timing',
  '判定'       => 'list-roll',
  '対象'       => 'list-target',
  '射程'       => 'list-range',
  'コスト'     => 'list-cost',
  'ＳＬ上限'   => 'list-skill-limit',
  '使用条件'   => 'list-reqd',
  '重複'       => 'list-yes-no',
  '構造'       => 'list-structure',
  'カスタマイズ' => 'list-yes-no',
  '条件'       => 'list-trap-condition',
);
my $trapTargetValueList = 'list-trap-target';
my %itemValueLists = (
  '武器' => {
    '種別'     => 'list-weapon-type',
    '射程'     => 'list-weapon-range',
    '装備部位' => 'list-weapon-usage',
  },
  '防具'   => { '装備部位' => 'list-other-armour-usage' },
  'その他' => { '種別' => 'list-other-item-type' },
);
my %itemDefaults = (
  '盾'     => { '種別' => '盾', '装備部位' => '片' },
  '防具'   => { '種別' => '防具' },
  '装身具' => { '種別' => '装身具' },
);
my %categoryDefaults = map { $_ => { '種別' => $categoryNames{$_} } } qw/trap object/;

sub recordList { return data::other::recordList(); }
sub categories { return map { $_->[0] } @categories; }
sub categoryName { return $categoryNames{$_[0] // ''} // ''; }
sub itemSubcategories { return @itemSubcategories; }
sub itemSubcategory { return exists $itemPresets{$_[0] // ''} ? $_[0] : 'その他'; }
sub noteHeading { return $noteHeadings{$_[0] // ''} // $noteHeadings{''}; }

sub subcategoryName {
  my ($pc) = @_;
  my $category = $pc->{category} // '';
  return itemSubcategory($pc->{subcategory}) if $category eq 'item';
  return $pc->{skillSubcategory} // '' if $category eq 'skill';
  return $pc->{miscSubcategory} // '' if $category eq 'misc';
  return '';
}

sub editorSchema {
  return {
    itemPresets => \%itemPresets,
    presets => \%presets,
    valueLists => \%valueLists,
    trapTargetValueList => $trapTargetValueList,
    itemValueLists => \%itemValueLists,
    itemDefaults => \%itemDefaults,
    categoryDefaults => \%categoryDefaults,
    noteHeadings => \%noteHeadings,
  };
}

sub fieldLabels {
  my %labels = map { $_ => 1 } map { @$_ } (values %itemPresets, values %presets);
  return sort keys %labels;
}

sub valueListIds {
  my %ids = map { $_ => 1 } ($trapTargetValueList, values %valueLists, map { values %$_ } values %itemValueLists);
  return sort keys %ids;
}

sub preset {
  my ($pc) = @_;
  my $category = $pc->{category} // '';
  return $itemPresets{itemSubcategory($pc->{subcategory})} if $category eq 'item';
  return $presets{$category} // [];
}

sub rows { return data::other::rows(@_, preset($_[0])); }

1;
