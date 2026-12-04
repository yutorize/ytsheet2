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

  ### カウント・レベル・爵位 --------------------------------------------------
  my $makePeerageRank = $set::peerageRank{$pc{makePeerage} // ''};
  $pc{countsTotal} = $makePeerageRank ? $makePeerageRank->{counts} : 0;
  foreach my $num (0 .. $pc{historyNum}){ $pc{countsTotal} += s_eval($pc{"history${num}Counts"}); }
  foreach my $num (1 .. $pc{academySupportNum}){ $pc{countsUsed} += $pc{"academySupport${num}Cost"}; }
  foreach my $num (1 .. $pc{artifactNum}){ $pc{countsUsed} += $pc{"artifact${num}Cost"} * $pc{"artifact${num}Quantity"}; }
  $pc{countsRest} = $pc{countsTotal} - $pc{countsUsed};

  $pc{level} = int($pc{countsTotal} / 1000);
  foreach my $key (
    sort { $set::peerageRank{$a}{lv} <=> $set::peerageRank{$b}{lv} } keys %set::peerageRank
  ){
    if($pc{countsTotal} >= $set::peerageRank{$key}{counts}){
      $pc{peerage} = $key;
    }
  }
  $pc{peerage} = '' unless exists $set::peerageRank{$pc{peerage} // ''};

  ### 資源 --------------------------------------------------
  foreach my $type ('Food','Tech','Horse','Mineral','Forest','Funds'){
    $pc{"resource${type}Total"} = 1;
    foreach my $i (1 .. $pc{characteristicNum}){
      $pc{"resource${type}Total"} += $pc{"characteristic${i}${type}"};
    }
      $pc{"resource${type}Total"} += $pc{"grow${type}"};

    $pc{"resource${type}Used"} = 0;
    foreach my $i (1 .. $pc{forceNum}){
      $pc{"resource${type}Used"} += $pc{"force${i}Cost${type}"};
    }
  }

  ### 0を消去 --------------------------------------------------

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
  $NL{countryName} = normalizeListName($pc{countryName}, undef, 108);
  $NL{playerName}  = normalizeListText($pc{playerName}, 25);
  $NL{lordName}    = normalizeListName($pc{lordName}, undef, 108);
  $NL{level}       = max(1, min(listIntegerOverflow(), $pc{level}));
  $NL{countsTotal} = limitListInteger($pc{countsTotal}, -listIntegerOverflow(), calculated => 1);
  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{countryName}, $NL{playerName}, formatListGroup($pc{group}, [@set::groups, @set::groups_country]),
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
    $NL{lordName}, $NL{level}, $NL{countsTotal}, $pc{peerage},
    getLastSession(\%pc),
  ).'<>';

  return %pc;
}

1;
