################## その他データ保存 ##################
use strict;
use utf8;

require $::core_dir . '/lib/dx3/data-other.pl';

sub dataCalc {
  my %pc = %{$_[0]};

  ### レコードの並び順とリンクID --------------------------------------------------
  my $records = data::dx3_other::recordList();
  my $saving = ($::in{mode} // '') =~ /\A(?:make|save)\z/;
  if(my $formError = $records->normalizeForm(\%pc, requireLinkIds => $saving)){ error($formError); }
  my @prefixes = $records->prefixes(\%pc);
  delete @pc{qw/pageTitle pageSummary/} if @prefixes == 1;

  ### 分類と必須項目の確認 --------------------------------------------------
  my $category = $pc{category} // '';
  $pc{category} = $category = '' unless length data::dx3_other::categoryName($category);
  if($saving){
    error('400:大分類を選択してください。') if $category eq '';
    error('400:名称を入力してください。') if grep { ($pc{"${_}dataName"} // '') !~ /\S/ } @prefixes;
  }
  # selectInputの補助欄を取り除き、選択中の分類に対応する入力値を保存する。
  delete @pc{qw/subcategoryFree subcategorySelect syndromeFree syndromeSelect/};
  delete @pc{qw/subcategory uniqueItem specialItem/} unless $category eq 'item';
  delete $pc{itemClassificationNote} unless $pc{uniqueItem} || $pc{specialItem};
  $pc{itemClassificationNote} = trim($pc{itemClassificationNote}) if defined $pc{itemClassificationNote};
  delete @pc{qw/syndrome easyEffect enemyEffect/} unless $category eq 'effect';
  delete $pc{dloisSubcategory} unless $category eq 'dlois';
  delete $pc{miscSubcategory} unless $category eq 'misc';

  ### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc, 'pageSummary', map { "${_}note" } @prefixes);
  return %pc unless $::mode_save;

  ### エスケープ --------------------------------------------------
  $pc{$_} = escapePcData($pc{$_}) foreach keys %pc;
  $pc{tags} = normalizeHashtags($pc{tags});

  ### updatedLine --------------------------------------------------
  my $forbidden = $pc{forbidden} // '';
  # 一覧に出すシート名と、名称検索に使う各レコード名をまとめる。
  my @names = @prefixes > 1 && $forbidden ne 'all'
    ? map { $pc{"${_}dataName"} } @prefixes : ();
  my $name = formatRecordListNames($records->sheetName(\%pc), defined($records->sheetTitle(\%pc)), @names);
  my $author = normalizeListText($pc{author}, 25);
  my @subcategories = otherListSubcategories(\%pc, \@prefixes, $forbidden);
  my $sub = join '／', limitRecordListCount(map { escapeThanSign(normalizeListText($_, 40)) } @subcategories);

  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $name, $author, $category, $sub, formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
  ).'<>';
  return %pc;
}

### 一覧用の小分類 --------------------------------------------------
sub otherListSubcategories {
  my ($pc, $prefixes, $forbidden) = @_;
  return () if $forbidden eq 'all';
  my $category = $pc->{category} // '';
  if($category eq 'effect'){
    return map { $_ eq '一般' ? '一般エフェクト' : $_ } data::dx3_other::effectClassification($pc);
  }
  return ($pc->{dloisSubcategory}) if $category eq 'dlois';
  return ($pc->{miscSubcategory}) if $category eq 'misc';

  my $isItem = $category eq 'item';
  return () unless $isItem || $category eq 'elois';
  my @classification = $isItem ? (data::dx3_other::itemClassification($pc)) : ();
  my $fallback = $isItem ? ($pc->{subcategory} // '') : '';
  # データ秘匿時は、シート共通の小分類を使う。
  return (@classification, $fallback) if $forbidden eq 'battle';
  # 自由記入では行の位置が変わるため、各レコードから項目名で探す。
  my $label = $isItem ? '種別' : '衝動';
  my $labelPrefix = $isItem ? '' : "$label：";
  return (@classification, map {
    my ($row) = grep { trim($_->{LABEL}) eq $label && trim($_->{VALUE}) ne '' } data::dx3_other::rows($pc, $_);
    $row ? $labelPrefix.trim($row->{VALUE}) : $fallback;
  } @$prefixes);
}

1;
