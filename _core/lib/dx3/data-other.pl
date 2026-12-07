################## その他データ定義 ##################
use strict;
use utf8;

package data::dx3_other;

require $::core_dir . '/lib/data-record-list.pl';

### 複数レコードの保存項目 --------------------------------------------------
# 並べ替えや個別表示のときに、レコードと一緒に移すキーを指定する。
my $records = data::record_list->new(
  key => 'other',
  label => 'データ',
  nameField => 'dataName',
  titleField => 'otherPageTitle',
  fields => qr/\A(?:dataName|note|data(?:Custom|Num|[0-9]+(?:Label|Value)))\z/,
);

### 分類 --------------------------------------------------
my @categories = (
  [general   => 'ジェネラルアイテム'],
  [unique    => 'ユニークアイテム'],
  [special   => 'スペシャルアイテム'],
  [effect    => 'エフェクト'],
  [dlois     => 'Dロイス'],
  [elois     => 'Eロイス'],
);
my %categoryNames = map { @$_ } @categories;
my @itemCategories = qw/general unique special/;
my %isItemCategory = map { $_ => 1 } @itemCategories;
my $customizationSubcategory = 'アイテムカスタマイズ';
my @itemSubcategories = (qw/武器 防具 ヴィークル コネ 一般アイテム/, $customizationSubcategory);

### 可変項目の定義 --------------------------------------------------
# 編集画面の初期表示、ブラウザーでの切り替え、閲覧で同じラベル定義を使う。
my %itemFields = (
  '武器'       => [qw/種別 技能 命中 攻撃力 ガード値 射程/],
  '防具'       => [qw/種別 ドッジ 行動 装甲値/],
  'ヴィークル' => [qw/種別 技能 攻撃力 行動 装甲値 全力移動/],
  'コネ'       => [qw/種別 技能/],
  '一般アイテム' => ['種別'],
  ''           => ['種別'],
);
my %presets = (
  effect    => { '' => [qw/最大レベル タイミング 技能 難易度 対象 視界 侵蝕値 制限/] },
  elois     => { '' => [qw/タイミング 技能 難易度 対象 視界 衝動/] },
  dlois     => { '' => [] },
);
foreach my $category (@itemCategories){
  # アイテムの基本項目を共有し、大分類ごとにコストの欄を選ぶ。
  my $cost = $category eq 'general' ? '購入／常備化' : '必要経験点';
  $presets{$category} = { map { $_ => [@{ $itemFields{$_} }, $cost] } keys %itemFields };
  $presets{$category}{$customizationSubcategory} = [qw/種別 必要経験点/];
}

# 標準ラベルに対応する閲覧用のクラス。自由記入のラベルも、この対応表で照合する。
my %fieldClasses = (
  '種別'         => 'type',
  '技能'         => 'skill',
  '命中'         => 'accuracy',
  '攻撃力'       => 'attack-power',
  'ガード値'     => 'guard',
  '射程'         => 'range',
  '購入／常備化' => 'purchase-stock',
  'ドッジ'       => 'dodge',
  '行動'         => 'initiative',
  '装甲値'       => 'armor',
  '全力移動'     => 'full-move',
  '必要経験点'   => 'required-exp',
  '最大レベル'   => 'max-level',
  'タイミング'   => 'timing',
  '難易度'       => 'difficulty',
  '対象'         => 'target',
  '視界'         => 'sight',
  '侵蝕値'       => 'encroachment',
  '制限'         => 'restriction',
  '衝動'         => 'impulse',
);

### 可変項目の入力候補 --------------------------------------------------
my %valueLists = (
  '技能'       => 'list-effect-skill',
  'タイミング' => 'list-timing',
  '難易度'     => 'list-dfclty',
  '対象'       => 'list-target',
  '射程'       => 'list-range',
  '視界'       => 'list-range',
  '侵蝕値'     => 'list-encroach',
  '制限'       => 'list-restrict',
  '衝動'       => 'list-impulse',
);
# アイテムの種別と技能は小分類ごとの候補を使う。空のキーは共通の候補。
my %itemValueLists = (
  '種別' => {
    '武器'       => 'list-weapon-type',
    '防具'       => 'list-armor-type',
    'ヴィークル' => 'list-vehicle-type',
    ''           => 'list-item-type',
  },
  '技能' => {
    '武器'       => 'list-weapon-skill',
    'ヴィークル' => 'list-vehicle-skill',
    ''           => 'list-item-skill',
  },
);

sub recordList { return $records; }
sub categories { return map { $_->[0] } @categories; }
sub canonicalCategory { return ($_[0] // '') eq 'customize' ? 'unique' : ($_[0] // ''); }
sub categoryName { return $categoryNames{canonicalCategory($_[0])} // ''; }
sub isItemCategory { return $isItemCategory{$_[0] // ''}; }
sub itemSubcategories { return @itemSubcategories; }
sub fieldClass { return $fieldClasses{$_[0] // ''}; }

sub editorSchema {
  return {
    itemCategories => \@itemCategories,
    presets => \%presets,
    valueLists => \%valueLists,
    itemValueLists => \%itemValueLists,
  };
}

sub valueListIds {
  my @itemLists = map { values %$_ } values %itemValueLists;
  my %ids = map { $_ => 1 } (values %valueLists, @itemLists);
  return sort keys %ids;
}

sub preset {
  my ($category, $subcategory) = @_;
  my $choices = $presets{$category // ''} // {};
  # 小分類が空欄または独自の値なら、大分類の既定項目を使う。
  return $choices->{$subcategory // ''} // $choices->{''} // [];
}

### 旧形式の変換 --------------------------------------------------
sub upgrade {
  my %pc = %{$_[0]};
  if(($pc{category} // '') eq 'customize'){
    $pc{category} = canonicalCategory($pc{category});
    $pc{subcategory} = $customizationSubcategory;
  }
  # レコード番号を保ったまま旧形式のキーを書き換える。新形式の値があれば優先する。
  my %renamed = (Name => 'dataName', Effect => 'note');
  foreach my $key (keys %pc){
    my ($prefix, $field) = $key =~ /\A(other[0-9]+_)?other(Name|Effect|Data(?:Custom|Num|[0-9]+(?:Label|Value)))\z/;
    next unless defined $field;
    my $name = ($prefix // '').($renamed{$field} // lcfirst($field));
    my $value = delete $pc{$key};
    $pc{$name} = $value unless exists $pc{$name};
  }
  return %pc;
}

### 保存済みの可変項目 --------------------------------------------------
sub rows {
  my ($pc, $prefix) = @_;
  my $field = "${prefix}data";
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

  # 固定ラベルのときは名前で値を対応させ、現在の分類の項目順に揃える。
  my %values = map { $_->{LABEL} => $_->{VALUE} } reverse @rows;
  return map { +{ LABEL => $_, VALUE => $values{$_} // '' } }
    @{ preset($pc->{category}, $pc->{subcategory}) };
}

### エフェクトの分類表示 --------------------------------------------------
# 一覧用にはチェック欄の名称を短くする。
sub effectClassification {
  my ($pc, $short) = @_;
  return grep { defined($_) && length($_) } (
    $pc->{syndrome},
    ($pc->{easyEffect} ? ($short ? 'イージー' : 'イージーエフェクト') : ()),
    ($pc->{enemyEffect} ? ($short ? 'エネミー' : 'エネミーエフェクト') : ()),
  );
}

1;
