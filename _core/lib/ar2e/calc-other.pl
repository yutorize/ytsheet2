################## その他データ保存 ##################
use strict;
use utf8;

require $::core_dir . '/lib/ar2e/data-other.pl';

sub dataCalc {
  my %pc = %{$_[0]};

  ### レコードの並び順とリンクID --------------------------------------------------
  my $records = data::ar2e_other::recordList();
  my $saving = ($::in{mode} // '') =~ /\A(?:make|save)\z/;
  if(my $formError = $records->normalizeForm(\%pc, requireLinkIds => $saving)){ error($formError); }
  my @prefixes = $records->prefixes(\%pc);
  delete @pc{qw/pageTitle pageSummary/} if @prefixes == 1;

  ### 分類と必須項目の確認 --------------------------------------------------
  my $category = $pc{category} // '';
  $pc{category} = $category = '' unless length data::ar2e_other::categoryName($category);
  if($saving){
    error('400:大分類を選択してください。') if $category eq '';
    error('400:名称を入力してください。') if grep { ($pc{"${_}dataName"} // '') !~ /\S/ } @prefixes;
  }
  if($category eq 'item'){
    $pc{subcategory} = data::ar2e_other::itemSubcategory($pc{subcategory});
  }
  else {
    delete $pc{subcategory};
  }
  delete $pc{skillSubcategory} unless $category eq 'skill';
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
  my $sub = otherListSubcategoryField(\%pc, \@prefixes, $forbidden);
  my $summary = formatListPageSummary($pc{pageSummary}, $forbidden);

  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $name, $author, $category, $sub, formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
    $summary,
  ).'<>';
  return %pc;
}

### 一覧用の小分類 --------------------------------------------------
sub otherListSubcategoryField {
  my ($pc, $prefixes, $forbidden) = @_;
  return '' if $forbidden eq 'all';
  my $subcategory = data::ar2e_other::subcategoryName($pc);
  return data::other::formatListSubcategories($subcategory) unless ($pc->{category} // '') eq 'item';
  $subcategory = '' if $subcategory eq 'その他';
  return data::other::formatListSubcategories($subcategory) if $forbidden;
  return data::other::itemListSubcategoryField($pc, $prefixes, \&data::ar2e_other::rows, $subcategory, '');
}

1;
