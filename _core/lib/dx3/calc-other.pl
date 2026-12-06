################## その他データ保存 ##################
use strict;
use utf8;

require $::core_dir . '/lib/dx3/data-other.pl';

sub dataCalc {
  my %pc = %{$_[0]};
  my $records = data::dx3_other::recordList();
  my $saving = ($::in{mode} // '') =~ /\A(?:make|save)\z/;
  if(my $formError = $records->normalizeForm(\%pc, requireLinkIds => $saving)){ error($formError); }
  my @prefixes = $records->prefixes(\%pc);
  delete $pc{otherPageTitle} if @prefixes == 1;

  my $category = $pc{category} // '';
  $pc{category} = $category = '' unless length data::dx3_other::categoryName($category);
  if($saving){
    error('400:大分類を選択してください。') if $category eq '';
    error('400:名称を入力してください。') if grep { ($pc{"${_}otherName"} // '') !~ /\S/ } @prefixes;
  }
  delete @pc{qw/subcategoryFree subcategorySelect syndromeFree syndromeSelect/};
  delete $pc{subcategory} unless data::dx3_other::isItemCategory($category);
  delete @pc{qw/syndrome easyEffect enemyEffect/} unless $category eq 'effect';
  convertNewlinesToBrTag(\%pc, map { "${_}otherEffect" } @prefixes);
  return %pc unless $::mode_save;

  $pc{$_} = escapePcData($pc{$_}) foreach keys %pc;
  $pc{tags} = normalizeHashtags($pc{tags});

  my $forbidden = $pc{forbidden} // '';
  my @names = @prefixes > 1 && $forbidden ne 'all'
    ? map { $pc{"${_}otherName"} } @prefixes : ();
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

sub otherListSubcategories {
  my ($pc, $prefixes, $forbidden) = @_;
  return () if $forbidden eq 'all';
  my $category = $pc->{category} // '';
  return data::dx3_other::effectClassification($pc, 1) if $category eq 'effect';

  my $isItem = data::dx3_other::isItemCategory($category);
  return () unless $isItem || $category eq 'elois';
  my $fallback = $isItem ? ($pc->{subcategory} // '') : '';
  return ($fallback) if $forbidden eq 'battle';
  my $label = $isItem ? '種別' : '衝動';
  return map {
    my ($row) = grep { trim($_->{LABEL}) eq $label && trim($_->{VALUE}) ne '' } data::dx3_other::rows($pc, $_);
    $row ? $row->{VALUE} : $fallback;
  } @$prefixes;
}

1;
