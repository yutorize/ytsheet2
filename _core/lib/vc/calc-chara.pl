################## データ保存 ##################
use strict;
#use warnings;
use utf8;

require $set::data_races;
require $set::data_class;

sub dataCalc {
  my %pc = %{$_[0]};
  my %st;
  ### アップデート --------------------------------------------------
  if($pc{ver}){
    %pc = upgradeCharaData(\%pc);
  }

  ### 戦果点 --------------------------------------------------
  foreach my $num (0 .. $pc{historyNum}){ $pc{resultPoint} += s_eval($pc{"history${num}Result"}); }
  $pc{historyResultTotal} = $pc{resultPoint};
  foreach my $num (0 .. $pc{goodsNum}){ $pc{resultPoint} -= $pc{"goods${num}Cost"}; }
  foreach my $num (0 .. $pc{itemNum }){ $pc{resultPoint} -= $pc{"item${num}Cost"}; }

  ### 能力値 --------------------------------------------------
  $pc{staminaMax} = 5 + $pc{vitality} + $pc{staminaAdd};
  $pc{staminaHalf} = int($pc{staminaMax} / 2);

  foreach my $stt ('Acc','Spl','Eva','Atk','Det','Def','Mdf','Ini','Str'){
    $pc{'battleSubtotal'.$stt} = $pc{'battleBase'.$stt} + $pc{'battleRace'.$stt};
    $pc{'battleTotal'.$stt} = $pc{'battleSubtotal'.$stt};
    foreach my $type ('Weapon','Head','Body','Acc1','Acc2','Other'){
      $pc{'battleTotal'.$stt} += $pc{'battle'.$type.$stt};
    }
    $pc{'battleTotal'.$stt} += $pc{level};
  }
  $pc{hpMax} = $pc{battleTotalStr} + $pc{hpAdd};

  ### 0を消去 --------------------------------------------------
  foreach my $stt ('Acc','Spl','Eva','Atk','Det','Def','Mdf','Ini','Str'){
    foreach my $type ('Race','Weapon','Head','Body','Acc1','Acc2','Other'){
      delete $pc{'battle'.$type.$stt} if !$pc{'battle'.$type.$stt};
    }
  }
  #### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc,
    qw/freeNote freeHistory chatPalette/,
    ( map { 'words'.$_ } '', 2 .. ($set::image_maxcount || 1) ),
  );

  #### 保存処理でなければここまで --------------------------------------------------
  if(!$::mode_save){ return %pc; }

  #### エスケープ --------------------------------------------------
  $pc{$_} = escapePcData($pc{$_}) foreach (keys %pc);
  $pc{tags} = normalizeHashtags($pc{tags});

  ### updatedLine --------------------------------------------------
  my %NL;
  $NL{characterName} = normalizeListName($pc{characterName}, undef, 108);
  $NL{playerName}    = normalizeListText($pc{playerName}, 25);
  $NL{race}          = normalizeListText($pc{race}, 20);
  $NL{class}         = normalizeListText($pc{class}, 20);
  $NL{style1}        = normalizeListText($pc{style1}, 20);
  $NL{style2}        = normalizeListText($pc{style2}, 20);
  $NL{gender}        = normalizeListText($pc{gender}, 20);
  $NL{age}           = normalizeListText($pc{age}, 20);
  $NL{height}        = normalizeListText($pc{height}, 20);
  $NL{level}         = limitInteger($pc{level}, 0, 999);
  $NL{resultPointsTotal} = limitInteger($pc{resultPointsTotal}, 0, 999_999_999);

  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{characterName}, $NL{playerName}, formatListGroup($pc{group}),
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
    $NL{race}, $NL{class}, "$NL{style1}／$NL{style2}",
    $NL{level}, $NL{resultPointsTotal}, $NL{gender}, $NL{age}, $NL{height}, getLastSession(\%pc),
  ).'<>';

  return %pc;
}

1;
