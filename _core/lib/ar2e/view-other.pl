################## その他データ表示 ##################
use strict;
use utf8;
use open ":utf8";


### データ／テンプレート読込 #########################################################################
require $::core_dir . '/lib/ar2e/data-other.pl';

my $records = data::ar2e_other::recordList();
my $recordLinkId;
my ($data, $SHEET) = setupViewBase(
  groups => [],
  unescapeLinesKeys => ['pageSummary'],
  unescapeLinesRe => qr/\A(?:other[0-9]+_)?note\z/,
  unescapeSkipKeys => [$records->orderKey()],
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
my $category = $pc{category} // '';
my $defaultNoteHeading = data::ar2e_other::noteHeading($category);
my $fullyHidden = $pc{forbiddenMode} && $pc{forbidden} eq 'all';
my $sheetUrl = $pc{modeDownload} || $fullyHidden ? undef : sheetViewURL();
my @prefixes = $records->prefixes(\%pc);
my @linkIds = $records->order(\%pc);
my $multiple = @prefixes > 1;
my @entries;
unless($fullyHidden){
  foreach my $index (0 .. $#prefixes){
    my $prefix = $prefixes[$index];
    my $linkId = $linkIds[$index];
    my $name = $pc{"${prefix}dataName"} // '';
    my $noteHeading = $pc{"head_${prefix}note"} // $defaultNoteHeading;
    my $fields = $pc{forbiddenMode} ? [] : [data::ar2e_other::rows(\%pc, $prefix)];
    push @entries, {
      NAME => renderCharacterName($name),
      TOC_NAME => removeTags(removeRuby($name)),
      # リンクIDが欠けているデータでも、ページ内の目次から移動できるようにする。
      ANCHOR => $linkId // 'row-'.($index + 1),
      SINGLE_VIEW_URL => $multiple && defined($sheetUrl) && defined($linkId) ? "$sheetUrl&record=$linkId" : undef,
      NOTE => $pc{"${prefix}note"},
      NOTE_HEADING => $noteHeading,
      SHOW_NOTE_HEADING => @$fields || $noteHeading ne $defaultNoteHeading,
      Fields => $fields,
    };
  }
}

### シート共通の分類とタイトル --------------------------------------------------
my $subcategory = data::ar2e_other::subcategoryName(\%pc);
my $title = $fullyHidden ? '非公開データ' : $records->sheetName(\%pc) // '';
$SHEET->param(
  RecordEntries => \@entries,
  pageTitle => renderCharacterName($title),
  multipleRecords => $multiple,
  hasPageSummary => $multiple && (length($pc{pageSummary} // '') || defined $pc{head_pageSummary}),
  pageSummary => $pc{pageSummary},
  pageSummaryHeading => $pc{head_pageSummary} // '概要',
  categoryName => data::ar2e_other::categoryName($category),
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
  # 全秘匿は共通処理でマスクされる。データ秘匿時は概要・効果・可変項目を取り除く。
  return if $forbidden eq 'all';
  delete @$pc{'pageSummary', grep { /\A(?:other[0-9]+_)?(?:note|data[0-9]+(?:Label|Value))\z/ } keys %$pc};
}

1;
