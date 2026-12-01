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

  ### 最終参加卓 --------------------------------------------------
  foreach my $i (reverse 1 .. $pc{historyNum}){
    if($pc{"history${i}Gm"} && $pc{"history${i}Title"}){ $pc{lastSession} = removeTags unescapeTags $pc{"history${i}Title"}; last; }
  }

  ### updatedLine --------------------------------------------------
  my %NL;
  foreach ('characterName','playerName','gender','race','class','style1','style2','gender','age','height'){
    $NL{$_} = $pc{$_} =~ s/[|｜]([^|｜]+?)《.+?》/$1/gr;
    $NL{$_} = removeTags unescapeTags $NL{$_} =~ s/^\s|\s$//gr;
  }
  $NL{characterName} = truncateListText($NL{characterName}, 108);
  $NL{playerName}    = truncateListText($NL{playerName}, 25);
  $NL{race}   = truncateListText($NL{race}, 20);
  $NL{class}  = truncateListText($NL{class}, 20);
  $NL{style1} = truncateListText($NL{style1}, 20);
  $NL{style2} = truncateListText($NL{style2}, 20);
  $NL{gender} = truncateListText($NL{gender}, 20);
  $NL{age}    = truncateListText($NL{age}, 20);
  $NL{height} = truncateListText($NL{height}, 20);

  $::updatedLine =
    "$pc{id}<>$::file<>"
    . "$pc{birthTime}<>$::now<>$NL{characterName}<>$NL{playerName}<>$pc{group}<>"
    . setUpdatatLineImage(\%pc)."<> $pc{tags} <>$pc{hide}<>"

    . "$NL{race}<>$NL{class}<>$NL{style1}／$NL{style2}<>"
    . "$pc{level}<>$pc{resultPointsTotal}<>"
    . "$NL{gender}<>$NL{age}<>$NL{height}<>$pc{lastSession}<>";

  return %pc;
}

1;
