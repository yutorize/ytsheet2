################## データ保存 ##################
use strict;
#use warnings;
use utf8;

require $set::data_class;

sub dataCalc {
  my %pc = %{$_[0]};
  my %st;
  ### アップデート --------------------------------------------------
  if($pc{ver}){
    %pc = upgradeCharaData(\%pc);
  }

  ### 経験点 --------------------------------------------------
  my $level = int($pc{level});
  foreach my $num (0 .. $pc{historyNum}){ $pc{expTotal} += s_eval($pc{"history${num}Exp"}); }
  $pc{historyExpTotal} = $pc{expTotal};
  # 2から現在レベルまで、各レベルの10倍を合計する。
  $pc{expUsed} += ($level - 1) * ($level + 2) * 5 if $level >= 2;
  $pc{expRest} = $pc{expTotal} - $pc{expUsed};

  ### 装備 --------------------------------------------------
  foreach my $stt ('Weight','Acc','Init','Move','Guard'){
    $pc{"weaponTotal${stt}"} = 0;
    foreach my $category ('Main','Sub','Other'){
      $pc{"weaponTotal${stt}"} += $pc{"weapon${category}${stt}"};
    }
  }
  foreach my $stt ('Weight','Eva','DefWeapon','DefFire','DefShock','DefInternal','Init','Move'){
    $pc{"armorTotal${stt}"} = 0;
    foreach my $category ('Main','Sub','Other'){
      $pc{"armorTotal${stt}"} += $pc{"armor${category}${stt}"};
    }
  }
  foreach my $num (1 .. $pc{itemNum}){
    $pc{"itemsTotalWeight"} += $pc{"item${num}Weight"} * $pc{"item${num}Quantity"};
  }
  $pc{sttInitEquip} = $pc{weaponTotalInit} + $pc{armorTotalInit};
  $pc{sttMoveEquip} = $pc{weaponTotalMove} + $pc{armorTotalMove};

  $pc{totalWeight} = $pc{weaponTotalWeight} + $pc{armorTotalWeight} + $pc{itemsTotalWeight};

  ### 乗騎 --------------------------------------------------
  {
    my $num = 1;
    $pc{vehicleTotalAtk}        = $pc{"vehicle${num}Atk"};
    $pc{vehicleTotalAcc}        = $pc{"vehicle${num}Acc"}        + $pc{weaponTotalAcc};
    $pc{vehicleTotalEva}        = $pc{"vehicle${num}Eva"}        + $pc{armorTotalEva};
    $pc{vehicleTotalDefWeapon  }= $pc{"vehicle${num}DefWeapon"  }+ $pc{armorTotalDefWeapon};
    $pc{vehicleTotalDefFire    }= $pc{"vehicle${num}DefFire"    }+ $pc{armorTotalDefFire};
    $pc{vehicleTotalDefShock   }= $pc{"vehicle${num}DefShock"   }+ $pc{armorTotalDefShock};
    $pc{vehicleTotalDefInternal}= $pc{"vehicle${num}DefInternal"}+ $pc{armorTotalDefInternal};
    $pc{vehicleTotalInit}       = $pc{"vehicle${num}Init"}       + $pc{sttInitEquip};
    $pc{vehicleTotalMove}       = $pc{"vehicle${num}Move"}       + $pc{sttMoveEquip};
  }

  ### 能力値 --------------------------------------------------
  # レベル数にかかわらず、保存データにある成長欄だけを集計する。
  my @growthKeys = sort { length($a) <=> length($b) || $a cmp $b }
    grep { /\Astt(?:Str|Ref|Per|Int|Mnd|Emp)Grow([1-9][0-9]*)\z/ && $1 >= 2 && $1 <= $level } keys %pc;
  foreach my $key (@growthKeys){
    my $totalKey = $key =~ s/[0-9]+\z//r;
    $pc{$totalKey} += $pc{$key};
  }
  foreach my $stt ('Str','Ref','Per','Int','Mnd','Emp'){
    $pc{"stt${stt}Total"} = 0;
    $pc{"stt${stt}Grow"} += 0 if $level >= 2;
    foreach my $type ('Works','Make','Grow','Mod'){
      $pc{"stt${stt}Total"} += $pc{"stt${stt}${type}"};
    }
    $pc{"stt${stt}CheckBase"}  = int($pc{"stt${stt}Total"} / 3);
    $pc{"stt${stt}CheckTotal"} = $pc{"stt${stt}CheckBase"} + $pc{"stt${stt}Style"};
  }
  # HP/MP
  $pc{sttHpTotal} = $pc{sttStrWorks} +  $pc{sttStrMake};
  $pc{sttMpTotal} = $pc{sttMndWorks} +  $pc{sttMndMake};
  foreach ('Hp','Mp'){
    $pc{"stt${_}Total"} += $pc{"stt${_}Works"} + $pc{"stt${_}Style"} + $pc{"stt${_}Mod"};
    if($pc{level} > 1){ $pc{"stt${_}Total"} += ($pc{level} - 1) * $pc{"stt${_}GrowStyle"} }
  }
  # 行動値
  $pc{sttInitTotal} = int(($pc{sttPerTotal} + $pc{sttIntTotal}) / 2) + $pc{sttInitEquip} + $pc{sttInitMod};
  # 移動力
  $pc{sttMoveBase} = $pc{sttRefTotal} + $pc{sttMoveEquip} + $pc{sttMoveMod};
  $pc{sttMoveTotal} = int($pc{sttMoveBase} / 5) + 1;
  # 重量
  $pc{sttMaxWeight} = $pc{sttStrTotal}*2 + $pc{sttMaxWeightMod};
  # 天運
  $pc{sttFateTotal} = 3 + $pc{sttFateMod};

  ### 技能 --------------------------------------------------
  foreach my $stt ("Str","Ref","Per","Int","Mnd","Emp"){
    my $i = 1;
    foreach my $skill (@{$set::skill{$stt}}){
      if   ($pc{"skill${stt}${i}Lv"} < 2){ $pc{"skill${stt}${i}Lv"} = 2; }
      elsif($pc{"skill${stt}${i}Lv"} > 5){ $pc{"skill${stt}${i}Lv"} = 5; }
      $pc{"skill${stt}${i}Label"} = $skill;
      $i++;
    }
  }

  ### 0を消去 --------------------------------------------------
  foreach my $stt ('Str','Ref','Per','Int','Mnd','Emp'){
    foreach my $type ('Make','Other'){
      delete $pc{"stt${stt}${type}"} if !$pc{"stt${stt}${type}"};
    }
  }
  foreach my $stt ('Hp','Mp','Init','Move','Weight','Fate'){
    delete $pc{"stt${stt}Other"} if !$pc{"stt${stt}Other"};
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
  $NL{class}         = normalizeListText($pc{class}, 20);
  $NL{style}         = normalizeListText($pc{style}, 20);
  $NL{styleSub}      = normalizeListText($pc{styleSub}, 20);
  $NL{works}         = normalizeListText($pc{works}, 20);
  $NL{country}       = normalizeListText($pc{country}, 108);
  $NL{gender}        = normalizeListText($pc{gender}, 20);
  $NL{age}           = normalizeListText($pc{age}, 20);
  $NL{height}        = normalizeListText($pc{height}, 20);
  $NL{weight}        = normalizeListText($pc{weight}, 20);
  $NL{level}         = limitListInteger($pc{level}, 1);
  $NL{expTotal}      = limitListInteger($pc{expTotal}, -listIntegerOverflow(), calculated => 1);
  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{characterName}, $NL{playerName}, formatListGroup($pc{group}),
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
    $NL{class}, $NL{style}, $NL{styleSub}, $NL{works},
    $NL{level}, $NL{expTotal},
    $NL{country}, $NL{gender}, $NL{age}, $NL{height}, $NL{weight},
    getLastSession(\%pc),
  ).'<>';

  return %pc;
}

1;
