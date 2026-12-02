################## データ保存 ##################
use strict;
#use warnings;
use utf8;

sub dataCalc {
  my %pc = %{$_[0]};
  ### アップデート --------------------------------------------------
  #if($pc{ver}){
  #  %pc = upgradeClanData(\%pc);
  #}

  ### レベル・成長 --------------------------------------------------
  ## 履歴から
  $pc{level} = 0;

  foreach my $i (0 .. $pc{historyNum}){
    $pc{level} += s_eval($pc{"history${i}Level"});;
  }

  #### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc,
    qw/freeNote freeHistory chatPalette/,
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
  $NL{clanName}   = normalizeListText($pc{clanName}, 108);
  $NL{playerName} = normalizeListText($pc{playerName}, 25);
  $NL{leaderName} = normalizeListText($pc{leaderName}, 108);
  $NL{base}      = normalizeListText($pc{base});
  $NL{belong}    = normalizeListText($pc{belong});
  $NL{base}   = substr($pc{base}  , 0, 30).'..' if length($pc{base}  ) > 30;
  $NL{belong} = substr($pc{belong}, 0, 30).'..' if length($pc{belong}) > 30;
  $NL{rule}   = substr($pc{rule}  , 0, 50).'..' if length($pc{rule}  ) > 50;
  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{clanName}, $NL{playerName}, $pc{group},
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''), $pc{lastSession},
    $pc{level}, $NL{base}, $NL{belong}, $NL{rule}, $NL{leaderName},
  ).'<>';

  return %pc;
}

1;
