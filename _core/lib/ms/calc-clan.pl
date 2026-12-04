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

  ### updatedLine --------------------------------------------------
  my %NL;
  $NL{clanName}   = normalizeListName($pc{clanName}, undef, 108);
  $NL{playerName} = normalizeListText($pc{playerName}, 25);
  $NL{leaderName} = normalizeListText($pc{leaderName}, 108);
  $NL{base}       = normalizeListText($pc{base}, 30);
  $NL{belong}     = normalizeListText($pc{belong}, 30);
  $NL{rule}       = normalizeListText($pc{rule}, 50);
  $NL{level}      = limitListInteger($pc{level}, -listIntegerOverflow(), calculated => 1);
  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{clanName}, $NL{playerName},
    (@set::groups_clan ? formatListGroup($pc{group}, [@set::groups, @set::groups_clan]) : ''),
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''), getLastSession(\%pc),
    $NL{level}, $NL{base}, $NL{belong}, $NL{rule}, $NL{leaderName},
  ).'<>';

  return %pc;
}

1;
