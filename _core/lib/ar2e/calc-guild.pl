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
    %pc = upgradeGuildData(\%pc);
  }

  ### レベル・経験点 --------------------------------------------------
  if($::mode_save && ($pc{guildSupportNum} !~ /^[0-9]+$/ || $pc{guildSupportNum} < 2)){
    error('400:ギルドサポートは2行以上必要です。');
  }
  $pc{expTotal} = 0;
  $pc{expTotal} += s_eval($pc{"history".$_."Exp"}) foreach (1 .. $pc{historyNum});
  $pc{historyExpTotal} = $pc{expTotal};
  $pc{level} = ($pc{guildSupportNum} || 0) - 1;
  $pc{expUsed} = ($pc{level} - $pc{makeLv}) * ($pc{makeLv} + $pc{level} - 1) / 2 * 10;
  $pc{expRest} = $pc{expTotal} - $pc{expUsed};
  
  ### 収支履歴計算 --------------------------------------------------
  $pc{moneyTotal} = 0;
  my $cashbook = $pc{cashbook};
  $cashbook =~ s/::((?:[\+\-\*\/]?[0-9]+)+)/$pc{moneyTotal} += eval($1)/eg;
  
  ### 0を消去 --------------------------------------------------

  #### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc,
    qw/items cashbook freeNote freeHistory chatPalette/,
  );

  #### 保存処理でなければここまで --------------------------------------------------
  if(!$::mode_save){ return %pc; }

  #### エスケープ --------------------------------------------------
  $pc{$_} = escapePcData($pc{$_}) foreach (keys %pc);
  $pc{tags} = normalizeHashtags($pc{tags});

  ### updatedLine --------------------------------------------------
  my %NL;
  $NL{guildName}  = normalizeListName($pc{guildName}, undef, 108);
  $NL{playerName} = normalizeListText($pc{playerName}, 25);
  $NL{masterName} = normalizeListName($pc{masterName}, undef, 108);
  # ギルドレベルはサポート行数から1を引いた値。
  $NL{level}      = limitInteger($pc{guildSupportNum}, 2, listIntegerOverflow() + 1) - 1;
  $NL{levelOverflow} = $NL{level} == listIntegerOverflow() ? 1 : '';
  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{guildName}, $NL{playerName}, formatListGroup($pc{group}, \@set::groups_guild),
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''), getLastSession(\%pc),
    $NL{masterName}, $NL{level}, $NL{levelOverflow},
  ).'<>';

  return %pc;
}

1;
