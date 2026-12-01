################## データ保存 ##################
use strict;
#use warnings;
use utf8;

sub dataCalc {
  my %pc = %{$_[0]};
  ### アップデート --------------------------------------------------
  if($pc{ver}){
    %pc = upgradeCharaData(\%pc);
  }

  ### レベル・成長 --------------------------------------------------
  ## 履歴から
  $pc{enduranceGrow} = $pc{endurancePreGrow} || 0;
  $pc{operationGrow} = $pc{operationPreGrow} || 0;

  foreach my $i (0 .. $pc{historyNum}){
    if   ($pc{"history${i}Grow"} eq 'endurance') { $pc{enduranceGrow} += 2; }
    elsif($pc{"history${i}Grow"} eq 'operation') { $pc{operationGrow} += 1; }
  }
  $pc{growCount} = ($pc{enduranceGrow} / 2) + $pc{operationGrow};

  ### 能力値 --------------------------------------------------
  $pc{endurance} = $pc{enduranceType} + $pc{enduranceOutside} + $pc{enduranceInside} + $pc{enduranceAdd} + $pc{enduranceGrow};
  $pc{operation} = $pc{operationType} + $pc{operationOutside} + $pc{operationInside} + $pc{operationAdd} + $pc{operationGrow};

  ### キズナ --------------------------------------------------
  my $kizuna_count = 0;
  my $hibiware_count = 0;
  foreach (1 .. $pc{kizunaNum}){
    next if(!$pc{'kizuna'.$_.'Name'} && !$pc{'kizuna'.$_.'Note'} && !$pc{'kizuna'.$_.'Hibi'} && !$pc{'kizuna'.$_.'Ware'});
    $kizuna_count++;
    if($pc{'kizuna'.$_.'Ware'}){ $hibiware_count++; }
  }


  ### 0を消去 --------------------------------------------------
  #foreach (
  #  '',
  #){
  #  delete $pc{$_} if !$pc{$_};
  #}

  #### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc,
    qw/freeNote freeHistory chatPalette partner1Memory partner2Memory/,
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
  foreach ('characterName','playerName','class','negaiOutside','negaiInside','gender','age','belong'){
    $NL{$_} = $pc{$_} =~ s/[|｜]([^|｜]+?)《.+?》/$1/gr;
    $NL{$_} = removeTags unescapeTags $NL{$_} =~ s/^\s|\s$//gr;
  }
  $NL{characterName} = truncateListText($NL{characterName}, 108);
  $NL{playerName}    = truncateListText($NL{playerName}, 25);
  $NL{class}        = truncateListText($NL{class}, 10);
  $NL{negaiOutside} = truncateListText($NL{negaiOutside}, 10);
  $NL{negaiInside}  = truncateListText($NL{negaiInside}, 10);
  $NL{gender} = truncateListText($NL{gender}, 20);
  $NL{age}    = truncateListText($NL{age}, 20);
  $NL{belong} = substr($pc{belong}, 0, 30).'..' if length($pc{belong}) > 30;
  $::updatedLine =
    "$pc{id}<>$::file<>"
    . "$pc{birthTime}<>$::now<>$NL{characterName}<>$NL{playerName}<>$pc{group}<>"
    . setUpdatatLineImage(\%pc)."<> $pc{tags} <>$pc{hide}<>"

    . "$NL{class}<>$NL{negaiOutside}<>$NL{negaiInside}<>"
    . "$NL{gender}<>$NL{age}<>"
    . "$NL{belong}<>$pc{partner2On}<>"
    . "$kizuna_count<>$hibiware_count<>$pc{lastSession}<>";

  return %pc;
}

1;
