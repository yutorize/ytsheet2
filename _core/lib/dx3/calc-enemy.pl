################## データ保存 ##################
use strict;
#use warnings;
use utf8;

require $set::data_syndrome;
my %awakens;
my %impulses;
$awakens{@$_[0]} = @$_[1] foreach(@data::awakens);
$impulses{@$_[0]} = @$_[1] foreach(@data::impulses);

sub dataCalc {
  my %pc = %{$_[0]};
  ### アップデート --------------------------------------------------
  if($pc{ver}){
    %pc = upgradeEnemyData(\%pc);
  }

  calcDx3EnemyStatus(\%pc);

  ### 技能 --------------------------------------------------
  my %skill_name_to_id = (
    '白兵' => 'Melee',
    '射撃' => 'Ranged',
    'RC' => 'RC',
    '交渉' => 'Negotiate',
    '回避' => 'Dodge',
    '知覚' => 'Percept',
    '意志' => 'Will',
    '調達' => 'Procure',
  );
  foreach my $name ('Melee','Ranged','RC','Negotiate','Dodge','Percept','Will','Procure'){
    $pc{'skillTotal'.$name} = $pc{'skill'.$name};
  }
  foreach my $name ('Ride','Art','Know','Info'){
    foreach my $num (1 .. $pc{'skill'.$name.'Num'}){
      $pc{'skillTotal'.$name.$num} = $pc{'skill'.$name.$num};
      $skill_name_to_id{$pc{'skill'.$name.$num.'Name'}} = $name.$num if $pc{'skill'.$name.$num.'Name'};
    }
  }

  ### コンボ --------------------------------------------------
  foreach my $num (1 .. $pc{comboNum}){
    my $name = $pc{"combo${num}Skill"};
    my $id = $skill_name_to_id{$name};
    my $lv = $pc{"skill${id}"} + $pc{"skillAdd${id}"};
    my $stt = do {
      my $stt;
      if($name && $id){
        if   ($id =~ /Melee|Dodge|Ride/)      { $stt = $pc{sttTotalBody}; }
        elsif($id =~ /Ranged|Percept|Art/)    { $stt = $pc{sttTotalSense}; }
        elsif($id =~ /RC|Will|Know/)          { $stt = $pc{sttTotalMind}; }
        elsif($id =~ /Negotiate|Procure|Info/){ $stt = $pc{sttTotalSocial}; }
      }
      if($pc{"combo${num}Stt"}){
        if   ($pc{"combo${num}Stt"} eq '肉体'){ $stt = $pc{sttTotalBody}; }
        elsif($pc{"combo${num}Stt"} eq '感覚'){ $stt = $pc{sttTotalSense}; }
        elsif($pc{"combo${num}Stt"} eq '精神'){ $stt = $pc{sttTotalMind}; }
        elsif($pc{"combo${num}Stt"} eq '社会'){ $stt = $pc{sttTotalSocial}; }
      }
      $stt;
    };
    if($pc{"combo${num}Manual"}){
      $lv = 0; $stt = 0;
    }
    foreach (1..5) {
      my $dadd = $pc{"combo${num}DiceAdd".$_};
      my $fadd = $pc{"combo${num}FixedAdd".$_};
      $pc{"combo${num}Dice" .$_} = ($stt && $dadd) ? optimizeOperator("$stt+$dadd") : ($stt||$dadd) if !$pc{"combo${num}Dice" .$_};
      $pc{"combo${num}Fixed".$_} = ($lv  && $fadd) ? optimizeOperator("$lv+$fadd" ) : ($lv ||$fadd) if !$pc{"combo${num}Fixed".$_};
    }
  }

  ### 0を消去 --------------------------------------------------
  foreach (
    'skillMelee','skillRanged','skillRC','skillNegotiate',
    'skillDodge','skillPercept','skillWill','skillProcure',
  ){
    delete $pc{$_} if !$pc{$_};
  }
  foreach (
    'Ride','Art','Know','Info',
  ){
    foreach my $num (1..$pc{'skill'.$_.'Num'}){
      delete $pc{'skill'.$_.$num} if !$pc{'skill'.$_.$num};
    }
  }

  #### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc,
    qw/freeNote chatPalette/,
    ( map { 'words'.$_ } '', 2 .. ($set::image_maxcount || 1) ),
    ( map { "combo${_}Note"   } 1..$pc{comboNum} ),
    ( map { "weapon${_}Note"  } 1..$pc{weaponNum} ),
    ( map { "armor${_}Note"   } 1..$pc{armorNum} ),
    ( map { "vehicle${_}Note" } 1..$pc{vehicleNum} ),
    ( map { "item${_}Note"    } 1..$pc{itemNum} ),
  );

  #### 保存処理でなければここまで --------------------------------------------------
  if(!$::mode_save){ return %pc; }

  ### 一覧用の副能力値 --------------------------------------------------
  # 保存時に改行が除かれるため、一覧用の副能力値も保存後の入力から求める。
  my @statKeys = qw/maxHp initiative armor encroach syndrome1 syndrome2/;
  push @statKeys, map { ("stt$_", "sttSyn1$_", "sttSyn2$_") } qw/Body Sense Mind/;
  my @withNewlines = grep { ($pc{$_} // '') =~ /[\r\n]/ } @statKeys;
  my $listPc = \%pc;
  if(@withNewlines){
    $listPc = { %pc };
    $listPc->{$_} =~ tr/\r\n//d foreach @withNewlines;
    calcDx3EnemyStatus($listPc);
  }

  my %NL;
  my $maxValue = 999_999_999;
  $NL{maxHpTotal} = $listPc->{maxHp} eq ''
    ? max(0, min($maxValue, $listPc->{maxHpTotal}))
    : limitInteger($listPc->{maxHpTotal}, 0, $maxValue);
  $NL{initiativeTotal} = $listPc->{initiative} eq ''
    ? max(0, min($maxValue, $listPc->{initiativeTotal}))
    : limitInteger($listPc->{initiativeTotal}, 0, $maxValue);
  $NL{$_} = limitInteger($listPc->{$_}, 0, $maxValue) foreach qw/armorTotal encroachTotal/;

  #### エスケープ --------------------------------------------------
  $pc{$_} = escapePcData($pc{$_}) foreach (keys %pc);
  $pc{tags} = normalizeHashtags($pc{tags});

  ### updatedLine --------------------------------------------------
  $NL{name}      = normalizeListName($pc{enemyName}, $pc{aka}, 108);
  $NL{author}    = normalizeListText($pc{author}, 25);
  $NL{enemyType} = normalizeListText($pc{enemyType}, 25);
  $NL{stage}     = normalizeListText($pc{stage}, 50);
  my @loises;
  foreach my $num (1 .. $pc{effectNum}){
    next unless $pc{"effect${num}Type"} =~ /\A[de]lois\z/;
    my $lois = normalizeListText($pc{"effect${num}Name"}, 30, sub {
      my ($name) = @_;
      $name =~ s/[:：].+?$//g;
      return $name =~ s#/#／#gr;
    });
    next unless length($lois);
    push @loises, $lois;
    last if @loises >= 7;
  }
  sub synCheck {
    my $syn = shift;
    if($syn eq ''){ return '' }
    if(grep { $_ eq $syn } @data::syndromes){ return $syn; }
    $syn = normalizeListText($syn, 20);
    return "その他:$syn";
  }
  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{name}, $NL{author}, '',
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
    $NL{enemyType}, $NL{stage},
    join('/', synCheck($pc{syndrome1}), synCheck($pc{syndrome2}), synCheck($pc{syndrome3})),
    $NL{maxHpTotal}, $NL{initiativeTotal}, $NL{armorTotal}, $NL{encroachTotal},
    join('/', @loises),
  ).'<>';

  return %pc;
}

sub calcDx3EnemyStatus {
  my ($pc) = @_;

  ### 能力値 --------------------------------------------------
  my %status = (0=>'body', 1=>'sense', 2=>'mind', 3=>'social');

  foreach my $num (keys %status){
    my $name = $status{$num};
    my $Name = ucfirst $name;

    if ($pc->{'stt'.$Name} eq ''){
      my $base = 0;
      if($data::syndrome_status{$pc->{syndrome1}}){ $pc->{'sttSyn1'.$Name} = $data::syndrome_status{$pc->{syndrome1}}[$num] }
      if($data::syndrome_status{$pc->{syndrome2}}){ $pc->{'sttSyn2'.$Name} = $data::syndrome_status{$pc->{syndrome2}}[$num] }
      $base += $pc->{'sttSyn1'.$Name};
      $base += $pc->{syndrome2} ? $pc->{'sttSyn2'.$Name} : $base;

      $pc->{'sttTotal'.$Name} = $base;
    }
    else {
      $pc->{'sttTotal'.$Name} = $pc->{'stt'.$Name};
    }
  }

  ### 副能力値 --------------------------------------------------
  if($pc->{maxHp} eq ''){ $pc->{maxHpTotal} = $pc->{sttTotalBody} * 2 + $pc->{sttTotalMind} + 20; }
  else { $pc->{maxHpTotal} = $pc->{maxHp}; }

  if($pc->{initiative} eq ''){ $pc->{initiativeTotal} = $pc->{sttTotalSense} * 2 + $pc->{sttTotalMind}; }
  else { $pc->{initiativeTotal} = $pc->{initiative}; }

  $pc->{dodgeTotal} = $pc->{dodge};
  $pc->{armorTotal} = $pc->{armor};
  $pc->{encroachTotal} = $pc->{encroach};
}

1;
