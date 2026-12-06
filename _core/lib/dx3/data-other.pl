use strict;
use utf8;

package data::dx3_other;

require $::core_dir . '/lib/data-record-list.pl';

my $records = data::record_list->new(
  key => 'other',
  label => 'データ',
  nameField => 'otherName',
  titleField => 'otherPageTitle',
  fields => qr/\Aother(?:Name|Effect|Data(?:Custom|Num|[0-9]+(?:Label|Value)))\z/,
);

my @categories = (
  [general   => 'ジェネラルアイテム'],
  [unique    => 'ユニークアイテム'],
  [special   => 'スペシャルアイテム'],
  [customize => 'アイテムカスタマイズ'],
  [effect    => 'エフェクト'],
  [elois     => 'Eロイス'],
  [dlois     => 'Dロイス'],
);
my %categoryNames = map { @$_ } @categories;
my @itemCategories = qw/general unique special customize/;
my %isItemCategory = map { $_ => 1 } @itemCategories;
my @itemSubcategories = qw/武器 防具 ヴィークル コネ 一般アイテム/;

my %itemFields = (
  '武器'       => [qw/種別 技能 命中 攻撃力 ガード値 射程/],
  '防具'       => [qw/種別 ドッジ 行動 装甲値/],
  'ヴィークル' => [qw/種別 技能 攻撃力 行動 装甲値 全力移動/],
  'コネ'       => [qw/種別 技能/],
  '一般アイテム' => ['種別'],
  ''           => ['種別'],
);
my %presets = (
  customize => { '' => [qw/種別 必要経験点/] },
  effect    => { '' => [qw/最大レベル タイミング 技能 難易度 対象 視界 侵蝕値 制限/] },
  elois     => { '' => [qw/タイミング 技能 難易度 対象 視界 衝動/] },
  dlois     => { '' => [] },
);
foreach my $category (qw/general unique special/){
  my $cost = $category eq 'general' ? '購入／常備化' : '必要経験点';
  $presets{$category} = { map { $_ => [@{ $itemFields{$_} }, $cost] } keys %itemFields };
}

sub recordList { return $records; }
sub categories { return map { $_->[0] } @categories; }
sub categoryName { return $categoryNames{$_[0] // ''} // ''; }
sub isItemCategory { return $isItemCategory{$_[0] // ''}; }
sub itemSubcategories { return @itemSubcategories; }
sub editorSchema { return { itemCategories => \@itemCategories, presets => \%presets }; }

sub preset {
  my ($category, $subcategory) = @_;
  my $choices = $presets{$category // ''} // {};
  return $choices->{$subcategory // ''} // $choices->{''} // [];
}

sub rows {
  my ($pc, $prefix) = @_;
  my $field = "${prefix}otherData";
  my $count = $pc->{"${field}Num"} // '0';
  my @positions;
  if($count =~ /\A[0-9]+\z/){
    if($count <= keys %$pc){
      @positions = 1 .. $count;
    }
    else {
      # 空欄は保存されないため、行数が保存キー数を超えるときは実在する欄だけを読む。
      my %present;
      foreach my $key (keys %$pc){
        my ($position) = $key =~ /\A\Q$field\E([1-9][0-9]*)(?:Label|Value)\z/;
        $present{$position} = 1 if defined($position) && $position <= $count;
      }
      @positions = sort { $a <=> $b } keys %present;
    }
  }
  my @rows = map { +{
    LABEL => $pc->{"$field${_}Label"} // '',
    VALUE => $pc->{"$field${_}Value"} // '',
  } } @positions;
  return @rows if $pc->{"${field}Custom"};

  my %values = map { $_->{LABEL} => $_->{VALUE} } reverse @rows;
  return map { +{ LABEL => $_, VALUE => $values{$_} // '' } }
    @{ preset($pc->{category}, $pc->{subcategory}) };
}

sub effectClassification {
  my ($pc, $short) = @_;
  return grep { defined($_) && length($_) } (
    $pc->{syndrome},
    ($pc->{easyEffect} ? ($short ? 'イージー' : 'イージーエフェクト') : ()),
    ($pc->{enemyEffect} ? ($short ? 'エネミー' : 'エネミーエフェクト') : ()),
  );
}

1;
