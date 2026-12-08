################## その他データ表示 ##################
use strict;
use utf8;
use open ":utf8";


### データ／テンプレート読込 #########################################################################
require $::core_dir . '/lib/dx3/data-other.pl';

my $records = data::dx3_other::recordList();
my $multilineKey = data::dx3_other::multilineKeyPattern();
my $recordLinkId;
my ($data, $SHEET) = setupViewBase(
  groups => [],
  unescapeLinesRe => $multilineKey,
  unescapeSkipKeys => [$records->orderKey(), 'itemClassificationNote'],
  nameSub => sub {
    my ($pc) = @_;
    # 個別表示では、対象レコードのデータに絞ってからタイトルを決める。
    $recordLinkId = selectViewRecord($pc, $records, sheetRecordSelector('d'));
    $pc->{titleName} = $records->sheetName($pc);
    $pc->{encodedNameLetter} = join '', ($pc->{pageTitle} // ''),
      map { $pc->{"${_}dataName"} // '' } $records->prefixes($pc);
  },
  logListSub => sub { setRecordLogLinks(@_, $records, $recordLinkId); },
);
our %pc = %$data;
setRecordViewParams($SHEET, $recordLinkId, $pc{dataName});

### レコードの表示 --------------------------------------------------
my $fullyHidden = $pc{forbiddenMode} && $pc{forbidden} eq 'all';
my $sheetUrl = $pc{modeDownload} || $fullyHidden ? undef : sheetViewURL();
my @prefixes = $records->prefixes(\%pc);
my @linkIds = $records->order(\%pc);
my $multiple = @prefixes > 1;
my $category = $pc{category} // '';
my @entries;
unless($fullyHidden){
  foreach my $index (0 .. $#prefixes){
    my $prefix = $prefixes[$index];
    my $linkId = $linkIds[$index];
    my $name = $pc{"${prefix}dataName"} // '';
    push @entries, {
      NAME => renderCharacterName($name),
      TOC_NAME => removeTags(removeRuby($name)),
      # リンクIDが欠けているデータでも、ページ内の目次から移動できるようにする。
      ANCHOR => $linkId // 'row-'.($index + 1),
      SINGLE_VIEW_URL => $multiple && defined($sheetUrl) && defined($linkId) ? "$sheetUrl&record=$linkId" : undef,
      EFFECT => $pc{"${prefix}note"},
      EFFECT_HEADING => $pc{"head_${prefix}note"} // '効果',
      DLoisText => $category eq 'dlois' ? [map {
        my ($field, $label) = @$_;
        +{
          CSS_CLASS => "other-view-$field",
          HEADING => $pc{"head_$prefix$field"} // $label,
          VALUE => $pc{$prefix.$field},
        }
      } grep { length($pc{$prefix.$_->[0]} // '') } data::dx3_other::dloisTextFields()] : [],
      Fields => $pc{forbiddenMode} ? [] : [map {
        my $label = $_->{LABEL};
        +{
          LABEL => $label,
          VALUE => $label eq 'タイミング' ? renderTiming($_->{VALUE}) : $_->{VALUE},
          CSS_CLASS => data::dx3_other::fieldClass($label),
        }
      } data::dx3_other::rows(\%pc, $prefix)],
    };
  }
}

### シート共通の分類とタイトル --------------------------------------------------
my $subcategory = (
  $category eq 'effect' ? join('／', data::dx3_other::effectClassification(\%pc, 0))
    : $category eq 'item' ? join('／', grep { length } (data::dx3_other::itemClassification(\%pc), $pc{subcategory} // ''))
    : $category eq 'dlois' ? ($pc{dloisSubcategory} // '')
    : ''
);
my $title = $fullyHidden ? '非公開データ' : $records->sheetName(\%pc) // '';
$SHEET->param(
  RecordEntries => \@entries,
  pageTitle => renderCharacterName($title),
  multipleRecords => $multiple,
  categoryName => data::dx3_other::categoryName($category),
  hasSubcategory => length($subcategory),
  subcategory => $subcategory,
  fullSheetUrl => defined($recordLinkId) ? $sheetUrl : undef,
);

### メニュー --------------------------------------------------
setSheetMenu();

### 出力 #############################################################################################
printFinalizedView();

### 閲覧禁止データのマスク --------------------------------------------------
sub maskPcData {
  my ($pc, $forbidden) = @_;
  # 全秘匿は共通処理でマスクされる。データ秘匿時は複数行の欄と可変項目を取り除く。
  return if $forbidden eq 'all';
  delete @$pc{grep { /$multilineKey/ || /\A(?:other[0-9]+_)?data[0-9]+(?:Label|Value)\z/ } keys %$pc};
}

1;
