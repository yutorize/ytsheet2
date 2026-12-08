################## その他データ定義 ##################
use strict;
use utf8;

package data::dx3_other;

require $::core_dir . '/lib/data-record-list.pl';

### 複数レコードの保存項目 --------------------------------------------------
my @dloisTextFields = (
  [flavor      => 'フレーバー'],
  [description => '解説'],
);
my $multilineFields = join '|', 'note', map { $_->[0] } @dloisTextFields;

# 並べ替えや個別表示のときに、レコードと一緒に移すキーを指定する。
my $records = data::record_list->new(
  key => 'other',
  label => 'データ',
  nameField => 'dataName',
  titleField => 'pageTitle',
  fields => qr/\A(?:dataName|$multilineFields|data(?:Custom|Num|[0-9]+(?:Label|Value)))\z/,
);

### 分類 --------------------------------------------------
my @categories = (
  [item      => 'アイテム'],
  [effect    => 'エフェクト'],
  [dlois     => 'Dロイス'],
  [elois     => 'Eロイス'],
);
my %categoryNames = map { @$_ } @categories;
my @itemSubcategories = qw/武器 防具 ヴィークル コネ 一般アイテム アイテムカスタマイズ/;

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
# アイテムの基本項目を共有し、ユニークアイテムの指定でコストの欄を切り替える。
my %itemPresets = map {
  $_ => {
    standard   => [@{ $itemFields{$_} }, '購入／常備化'],
    experience => [@{ $itemFields{$_} }, '必要経験点'],
  }
} keys %itemFields;
$itemPresets{'アイテムカスタマイズ'} = { standard => [qw/種別 必要経験点/] };
my %presets = (
  effect => [qw/最大レベル タイミング 技能 難易度 対象 視界 侵蝕値 制限/],
  elois  => [qw/タイミング 技能 難易度 対象 視界 衝動/],
  dlois  => [],
);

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
sub categoryName { return $categoryNames{$_[0] // ''} // ''; }
sub itemSubcategories { return @itemSubcategories; }
sub dloisTextFields { return @dloisTextFields; }
sub multilineKeyPattern { return qr/\A(?:other[0-9]+_)?(?:$multilineFields)\z/; }
sub fieldClass { return $fieldClasses{$_[0] // ''}; }

sub editorSchema {
  return {
    itemPresets => \%itemPresets,
    presets => \%presets,
    valueLists => \%valueLists,
    itemValueLists => \%itemValueLists,
  };
}

# 自由記入のラベル候補には、全分類の標準ラベルを重複なく並べる。
sub fieldLabels {
  my @itemLists = map { values %$_ } values %itemPresets;
  my %labels = map { $_ => 1 } map { @$_ } (@itemLists, values %presets);
  return sort keys %labels;
}

sub valueListIds {
  my @itemLists = map { values %$_ } values %itemValueLists;
  my %ids = map { $_ => 1 } (values %valueLists, @itemLists);
  return sort keys %ids;
}

sub preset {
  my ($pc) = @_;
  my $category = $pc->{category} // '';
  return $presets{$category} // [] unless $category eq 'item';

  # 独自の小分類にはアイテム共通の項目を使う。
  my $choices = $itemPresets{$pc->{subcategory} // ''} // $itemPresets{''};
  my $kind = $pc->{uniqueItem} ? 'experience' : 'standard';
  return $choices->{$kind} // $choices->{standard};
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
    @{ preset($pc) };
}

### アイテムの分類表示 --------------------------------------------------
# 両方にチェックがある場合はスペシャルアイテムとして表示する。
sub itemClassification {
  my ($pc) = @_;
  return 'ジェネラルアイテム' unless $pc->{uniqueItem} || $pc->{specialItem};

  my $name = $pc->{specialItem} ? 'スペシャルアイテム' : 'ユニークアイテム';
  my $note = $pc->{itemClassificationNote} // '';
  return length($note) ? "$name：$note" : $name;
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
