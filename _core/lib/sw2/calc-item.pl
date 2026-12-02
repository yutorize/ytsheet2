################## データ保存 ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";

#require $set::data_item;

sub dataCalc {
  my %pc = %{$_[0]};

  my $records = itemRecordList();
  if(my $formError = $records->normalizeForm(\%pc)){ error($formError); }
  my $itemNum = $records->count(\%pc);
  $pc{itemNum} = $itemNum;
  delete $pc{pageTitle} if $itemNum == 1;

  #### カテゴリのランク正規化 --------------------------------------------------
  my @prefixes = $records->prefixes(\%pc);
  foreach my $prefix (@prefixes){
    $pc{"${prefix}category"} =~ tr/ａ-ｚＡ-Ｚ/a-zA-Z/;
    $pc{"${prefix}category"} =~ s/(?<!\S)(〈[^〈〉\s]+〉)([BA]|SS?)(?=\s|\z)/$1.uc($2)/gie;
  }

  #### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc, 'description', map { "${_}effects" } @prefixes);
  
  #### 保存処理でなければここまで --------------------------------------------------
  if(!$::mode_save){ return %pc; }
  
  #### エスケープ --------------------------------------------------
  $pc{$_} = escapePcData($pc{$_}) foreach (keys %pc);
  $pc{tags} = normalizeHashtags($pc{tags});

  ### updatedLine --------------------------------------------------
  my %NL;
  $NL{type} = $pc{magic} ? '[ma]' : '';
  $NL{author}  = normalizeListText($pc{author}, 25);
  $NL{summary} = normalizeListText($pc{summary}, 35);
  $NL{price}   = normalizeListText($pc{price});
  $NL{age}     = normalizeListText($pc{age});
  my $nameMaxLength = 108;
  my @names;
  my @categories = map { normalizeListText($pc{"${_}category"}) } @prefixes;
  if($itemNum > 1){
    my @labelsByItem = splitItemListCategoryLabels(@categories);
    my $commonLabels = commonItemListCategoryLabels(@labelsByItem);
    if(defined $commonLabels){
      $NL{price} = join '／', map { normalizeListText($pc{"${_}price"}) } @prefixes;
    }
    else {
      $NL{price} = 'さまざま';
    }

    my $forbidden = $pc{forbidden} // '';
    if($forbidden eq '' || $forbidden eq 'battle'){
      @names = deduplicate(map { normalizeListText($pc{"${_}itemName"}, $nameMaxLength) } @prefixes);
      splice @names, 100 if @names > 100;
    }
    @categories = (itemListDisplayCategory($commonLabels, @labelsByItem)) if $forbidden ne '';
  }
  my $displayName = normalizeListText(itemSheetName(\%pc), $nameMaxLength);
  $NL{itemName} = joinRecordListNames($displayName, defined($records->sheetTitle(\%pc)), @names);
  $NL{category} = joinRecordListValues(@categories);
  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{itemName}, $NL{author}, $NL{category}, $NL{price}, $NL{age}, $NL{summary}, $NL{type},
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
  ).'<>';
  
  return %pc;
}

1;
