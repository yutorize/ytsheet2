################## データ保存 ##################
use strict;
#use warnings;
use utf8;

require $set::data_mons;

sub dataCalc {
  my %pc = %{$_[0]};

  ####  --------------------------------------------------
  $pc{partsNum} ||= 1;
  if(!$pc{taxa} && $pc{taxaSelect} eq 'その他'){ $pc{taxa} = 'その他' }

  #### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc,
    qw/skills description chatPalette/,
  );

  #### 保存処理でなければここまで --------------------------------------------------
  if(!$::mode_save){ return %pc; }

  #### エスケープ --------------------------------------------------
  $pc{$_} = escapePcData($pc{$_}) foreach (keys %pc);
  $pc{tags} = normalizeHashtags($pc{tags});

  ### updatedLine --------------------------------------------------
  my %NL;
  $NL{name} = $pc{characterName} ? $pc{characterName} : $pc{monsterName};
  $NL{name} = "【$NL{name}】" if $NL{name} eq $pc{monsterName} && $pc{mount};
  $NL{taxa} = ($pc{mount} ? '騎獣／':'')
           . (($pc{taxa} && !grep { @$_[0] eq $pc{taxa} } @data::taxa) ? 'その他:' : '')
           . $pc{taxa};
  $NL{lv} = ($pc{mount} && $pc{lv} eq '') ? "$pc{lvMin}-$pc{lvMax}" : $pc{lv};
  $NL{$_} = $pc{$_} foreach ('author','intellect','perception','weakness');
  $NL{$_} = $pc{mount} ? '' : $pc{$_} foreach ('disposition','initiative','habitat');
  $NL{price} = $pc{mount} ? "$pc{price}／$pc{priceRental}" : '';
  foreach (keys %NL){
    $NL{$_} = normalizeListText($NL{$_});
  }
  $NL{name}    = truncateListText($NL{name}, 108);
  $NL{author}  = truncateListText($NL{author}, 25);
  $NL{taxa}    = truncateListText($NL{taxa}, 20);
  $NL{intellect}   = truncateListText($NL{intellect}, 15);
  $NL{perception}  = truncateListText($NL{perception}, 15);
  $NL{disposition} = truncateListText($NL{disposition}, 15);
  $NL{initiative}  = truncateListText($NL{initiative}, 10);
  $NL{weakness}    = truncateListText($NL{weakness}, 25);
  $NL{habitat}     = truncateListText($NL{habitat}, 35);
  $pc{hide} = 'IN' if(!$pc{hide} && $pc{description} =~ /#login-only/i);
  $NL{hide} = $pc{hide} ? 1 : '';
  $NL{hide} = 'IN' if ($pc{hide} // '') eq 'IN';
  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{name}, $NL{author}, $NL{taxa}, $NL{lv},
    $NL{intellect}, $NL{perception}, $NL{disposition}, $pc{sin}, $NL{initiative}, $NL{weakness},
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), $NL{hide},
    $pc{partsNum}, $NL{habitat}, $NL{price},
  ).'<>';

  return %pc;
}

1;
