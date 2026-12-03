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
    #%pc = upgradeEnemyData(\%pc);
  }

  ## 上限カット --------------------------------------------------
  $pc{level} = 9999 if $pc{level} > 9999;
  $pc{level} = 0 if $pc{level} < 0;

  ### 属性 --------------------------------------------------
  $pc{element} = join ',', deduplicate split(',', $pc{element});
  $pc{element} ||= '―';

  ### 能力値 --------------------------------------------------
  foreach my $key (qw/Str Dex Agi Int Sen Mnd Luk/) {
    $pc{"stt$key"} = int($pc{"stt${key}Base"} / 3);
  }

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
  $NL{enemyName} = normalizeListName($pc{enemyName}, undef, 108);
  $NL{author}    = normalizeListText($pc{author}, 25);
  $NL{taxon} = $pc{taxon};
  $NL{taxon}   = 'その他' unless (grep  { $_ eq $NL{taxon} } @set::enemyTaxa);
  $NL{element} = $pc{element} =~ /\A[―地水火風光闇,]+\z/
    ? (join(',', deduplicate split(//, $pc{element} =~ s/,//gr)) || '―')
    : '他';
  $NL{race}   = normalizeListText($pc{race}, 30);
  $NL{level}  = limitInteger($pc{level}, 0, 999);

  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{enemyName}, $NL{author}, formatListGroup($pc{group}, \@set::groups_enemy),
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
    $NL{taxon}.($NL{race}?"($NL{race})":''), $NL{element}, $NL{level}, ($pc{isMob}?1:''),
  ).'<>';
  return %pc;
}

1;
