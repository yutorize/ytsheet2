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
  my $name = $pc{characterName} ? $pc{characterName} : $pc{monsterName};
  my $nameMaxLength = 108;
  if($name eq $pc{monsterName} && $pc{mount}){
    my $mountName = normalizeListName($name, undef, $nameMaxLength - 2,
      # 括弧内の前後の空白も表示に使う。
      normalize => sub { substr(normalizeListText("【$_[0]】"), 1, -1) },
      omitTruncation => 1,
    );
    $NL{name} = truncateListText("【$mountName】", $nameMaxLength);
  }
  else {
    $NL{name} = normalizeListName($name, undef, $nameMaxLength);
  }
  my $taxa = ($pc{mount} ? '騎獣／':'')
           . (($pc{taxa} && !grep { @$_[0] eq $pc{taxa} } @data::taxa) ? 'その他:' : '')
           . $pc{taxa};
  $NL{author}      = normalizeListText($pc{author}, 25);
  $NL{taxa}        = normalizeListText($taxa, 20);
  $NL{lv}          = normalizeListText(($pc{mount} && $pc{lv} eq '') ? "$pc{lvMin}-$pc{lvMax}" : $pc{lv});
  $NL{intellect}   = normalizeListText($pc{intellect}, 15);
  $NL{perception}  = normalizeListText($pc{perception}, 15);
  $NL{disposition} = normalizeListText($pc{mount} ? '' : $pc{disposition}, 15);
  $NL{initiative}  = normalizeListText($pc{mount} ? '' : $pc{initiative}, 10);
  $NL{weakness}    = normalizeListText($pc{weakness}, 25);
  $NL{habitat}     = normalizeListText($pc{mount} ? '' : $pc{habitat}, 35);
  $NL{price}       = normalizeListText($pc{mount} ? "$pc{price}／$pc{priceRental}" : '');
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
