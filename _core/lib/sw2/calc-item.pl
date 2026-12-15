################## データ保存 ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";

#require $set::data_item;

sub dataCalc {
  my %pc = %{$_[0]};

  my $records = itemRecordList();
  my $saving = ($::in{mode} // '') =~ /\A(?:make|save)\z/;
  if(my $formError = $records->normalizeForm(\%pc, requireLinkIds => $saving)){ error($formError); }
  my $itemNum = $records->count(\%pc);
  $pc{itemNum} = $itemNum;
  delete @pc{qw/pageTitle pageSummary/} if $itemNum == 1;

  #### カテゴリのランク正規化 --------------------------------------------------
  my @prefixes = $records->prefixes(\%pc);
  foreach my $prefix (@prefixes){
    $pc{"${prefix}category"} =~ tr/ａ-ｚＡ-Ｚ/a-zA-Z/;
    $pc{"${prefix}category"} =~ s/(?<!\S)(〈[^〈〉\s]+〉)([BA]|SS?)(?=\s|\z)/$1.uc($2)/gie;
  }

  #### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc, 'description', 'pageSummary', map { "${_}effects" } @prefixes);
  
  #### 保存処理でなければここまで --------------------------------------------------
  if(!$::mode_save){ return %pc; }
  
  #### エスケープ --------------------------------------------------
  $pc{$_} = escapePcData($pc{$_}) foreach (keys %pc);
  $pc{tags} = normalizeHashtags($pc{tags});

  ### updatedLine --------------------------------------------------
  my %NL;
  my $forbidden = $pc{forbidden} // '';
  $NL{type} = $pc{magic} ? '[ma]' : '';
  $NL{author}  = normalizeListText($pc{author}, 25);
  $NL{summary} = $itemNum > 1
    ? formatListPageSummary($pc{pageSummary}, $forbidden)
    : normalizeListText($pc{summary}, 35);
  $NL{price}   = normalizeListText($pc{price}, 25);
  # 秘匿シートの製作時期は、従来どおり先頭アイテムの値を一覧に出す。
  my @agePrefixes = $forbidden ne '' ? ('') : @prefixes;
  $NL{age} = formatItemListAges(map { $pc{"${_}age"} } @agePrefixes);
  my @names;
  my @categories = map { normalizeListText($pc{"${_}category"}) } @prefixes;
  my $displayCategory = $categories[0] // '';
  if($itemNum > 1){
    my @labelsByItem = splitItemListCategoryLabels(@categories);
    my $commonLabels = commonItemListCategoryLabels(@labelsByItem);
    if($itemNum <= 5 && defined($commonLabels)){
      $NL{price} = join '／', map { normalizeListText($pc{"${_}price"}, 25) } @prefixes;
    }
    else {
      $NL{price} = 'さまざま';
    }

    if($forbidden eq '' || $forbidden eq 'battle'){
      @names = map { $pc{"${_}itemName"} } @prefixes;
    }
    $displayCategory = itemListDisplayCategory($commonLabels, @labelsByItem);
    @categories = ($displayCategory) if $forbidden ne '';
  }
  $NL{itemName} = formatRecordListNames(itemSheetName(\%pc), defined($records->sheetTitle(\%pc)), @names);
  $NL{category} = formatItemListCategories($displayCategory, @categories);
  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{itemName}, $NL{author}, $NL{category}, $NL{price}, $NL{age}, $NL{summary}, $NL{type},
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
  ).'<>';
  
  return %pc;
}

1;
