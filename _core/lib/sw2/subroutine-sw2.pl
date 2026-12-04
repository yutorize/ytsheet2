use strict;
#use warnings;
use utf8;
use open ":utf8";
use CGI::Cookie;
use List::Util qw/max min/;
use Fcntl;

### サブルーチン-SW ##################################################################################

### ユニットステータス出力 --------------------------------------------------
sub createUnitStatus {
  my %pc = %{$_[0]};
  my $target = $_[1] || '';
  my @unitStatus;
  my @unitMemo;
  if ($pc{type} eq 'm'){
    my @n2a = ('','A' .. 'Z');
    if($pc{statusNum} > 1){ # 2部位以上
      my @hp; my @mp; my @def;
      my %multiple;
      foreach my $i (1 .. $pc{statusNum}){
        ($pc{"part${i}"} = $pc{"status${i}Style"}) =~ s/^.+[(（)](.+?)[)）]$/$1/;
        $multiple{ $pc{"part${i}"} }++;
      }
      my %count;
      foreach my $i (1 .. $pc{statusNum}){
        my $partname = $pc{"part${i}"};
        if($pc{mount}){
          if($pc{lv}){
            my $ii = ($pc{lv} - $pc{lvMin} +1);
            $i .= $ii > 1 ? "-$ii" : '';
          }
        }
        if($multiple{ $partname } > 1){
          $count{ $partname }++;
          $partname .= $n2a[ $count{ $partname } ];
        }
        my $hp  = convertStt($pc{"status${i}Hp"});
        my $mp  = convertStt($pc{"status${i}Mp"});
        push(@hp , {$partname.':HP' => $hp});
        push(@mp , {$partname.':MP' => $mp}) unless isEmptyValue($mp);
        push(@def, $partname.$pc{"status${i}Defense"});
      }
      @unitStatus = ();
      push(@unitStatus, @hp);
      push(@unitStatus, @mp) if $#mp >= 0;
      if ($target eq 'udonarium') {
        push(@unitStatus, {'防護' => join('／',@def)});
      } else {
        push(@unitMemo, '防護:'.join('／',@def));
      }
    }
    else { # 1部位
      my $i = 1;
      if($pc{mount}){
        if($pc{lv}){
          my $ii = ($pc{lv} - $pc{lvMin} +1);
          $i .= $ii > 1 ? "-$ii" : '';
        }
      }
      my $hp = convertStt($pc{"status${i}Hp"});
      my $mp = convertStt($pc{"status${i}Mp"});
      push(@unitStatus, { 'HP' => $hp });
      push(@unitStatus, { 'MP' => $mp }) unless isEmptyValue($mp);
      push(@unitStatus, { '防護' => $pc{"status${i}Defense"} });
    }

    if($pc{weakness} && $pc{weakness} ne 'なし'){
      if ($target eq 'udonarium') {
        push(@unitStatus, { '弱点' => $pc{weakness} });
      }
      else {
        push(@unitMemo, '弱点:'.$pc{weakness});
      }
    }
  }
  else {
    @unitStatus = (
      { 'HP' => $pc{hpTotal}.'/'.$pc{hpTotal} },
      { 'MP' => $pc{mpTotal}.'/'.$pc{mpTotal} },
      { '防護' => $pc{defenseTotal1Def} },
    );

    if (!$::SW2_0) {
      if ($pc{lvBar}) {
        push(@unitStatus, { '⤴' => '0' });
        push(@unitStatus, { '⤵' => '0' });
        push(@unitStatus, { '♡' => '0' });
      }
      if ($pc{lvGeo}) {
        push(@unitStatus, { '天' => '0' });
        push(@unitStatus, { '地' => '0' });
        push(@unitStatus, { '人' => '0' });
      }
      push(@unitStatus, { '陣気' => '0' }) if $pc{lvWar};
      push(@unitStatus, { '特殊失敗値' => '0' }) if ($pc{lvBib});
      if ($pc{lvFai}) {
        my @contractAttributes = ();
        foreach ([Earth => '土'], [Water => '水'], [Fire => '炎'], [Wind => '風'], [Light => '光'], [Dark => '闇']) {
          (my $attributeEn, my $attributeJa) = @{$_};
          next unless $pc{"fairyContract${attributeEn}"};
          push(@contractAttributes, $attributeJa);
        }
        push(@unitStatus, { 契約属性 => join('', @contractAttributes) });
      }
    }
  }
  if(@unitMemo){
    if ($target eq 'udonarium') {
      push(@unitStatus, {'メモ' => join("　",@unitMemo)});
    }
    if ($target eq 'ccfolia') {
      push(@unitStatus, {'メモ' => join("\n",@unitMemo)});
    }
    else {
      push(@unitStatus, {'メモ' => join("<br>",@unitMemo)});
    }
  }

  foreach my $key (split ',', $pc{unitStatusNotOutput}){
    @unitStatus = grep { !exists $_->{$key} } @unitStatus;
  }

  foreach my $num (1..$pc{unitStatusNum}){
    next if !$pc{"unitStatus${num}Label"};
    push(@unitStatus, { $pc{"unitStatus${num}Label"} => $pc{"unitStatus${num}Value"} });
  }

  return \@unitStatus;
}

### 自由記入技能 --------------------------------------------------
sub addFreeClassData {
  my ($pc, $classData, $classNames, $classCasterNames) = @_;
  %$classData = %data::class if !%$classData;
  @$classNames = @data::class_names if !@$classNames;
  @$classCasterNames = @data::class_caster if !@$classCasterNames;

  foreach my $num (1 .. $pc->{freeClassNum}) {
    my $name = $pc->{"freeClass${num}Name"};
    next unless $name && $pc->{"freeClass${num}Lv"};

    $classData->{$name} = {
      expTable => $pc->{"freeClass${num}ExpTable"},
      id       => "FC${num}",
      eName    => "freeclass${num}",
    };
    $pc->{"lvFC${num}"} = $pc->{"freeClass${num}Lv"};
    push @$classNames, $name;

    if ($pc->{"freeClass${num}Acc"}) { $classData->{$name}{accUnlock} = { lv => 1 }; }
    if ($pc->{"freeClass${num}Eva"}) { $classData->{$name}{evaUnlock} = { lv => 1 }; }
    if ($pc->{"freeClass${num}Magic"}) {
      $classData->{$name}{magic} = { jName => $pc->{"magicPowerNameFC${num}"} || '―' };
      push @$classCasterNames, $name if $classCasterNames;
    }
    if($pc->{"freeClass${num}Tec"} || $pc->{"freeClass${num}Agi"} || $pc->{"freeClass${num}Obs"} || $pc->{"freeClass${num}Kno"}){
      $classData->{$name}{package} = {};
      if ($pc->{"freeClass${num}Tec"}) { $classData->{$name}{package}{Tec} = { name => '技巧', stt => 'A' }; }
      if ($pc->{"freeClass${num}Agi"}) { $classData->{$name}{package}{Agi} = { name => '運動', stt => 'B' }; }
      if ($pc->{"freeClass${num}Obs"}) { $classData->{$name}{package}{Obs} = { name => '観察', stt => 'E' }; }
      if ($pc->{"freeClass${num}Kno"}) { $classData->{$name}{package}{Kno} = { name => '知識', stt => 'E' }; }
    }
  }
}

### 分類マーク --------------------------------------------------
sub checkSkillName {
  my $text = shift;
  my $markList = $::SW2_0 ? "[○◯〇＞▶〆☆≫»□☐☑🗨▽▼]|&gt;&gt;" : "[○◯〇△＞▶〆☆≫»□☐☑🗨]|&gt;&gt;";

  $text =~ s/^((?:$markList)+.+?)(　|$)/&replaceSkillName($1).$2/egim;
  return $text;

  sub replaceSkillName {
    my @names;
    foreach (split '、', $_[0]){
      $_ =~ s/^(?:$markList)+/&textToIcon($&)/egim;
      push(@names, $_);
    }
    return join('、', @names);
  }
}
sub textToIcon {
  my $text = shift;

  if($::SW2_0){
    $text =~ s{\[常\]|[○◯〇]}{<i class="s-icon passive"><span class="raw">&#91;常&#93;</span></i>}gi;
    $text =~ s{\[主\]|[＞▶〆]}{<i class="s-icon major0"><span class="raw">&#91;主&#93;</span></i>}gi;
    $text =~ s{\[補\]|[☆≫»]|&gt;&gt;}{<i class="s-icon minor0"><span class="raw">&#91;補&#93;</span></i>}gi;
    $text =~ s{\[宣\]|[□☐☑🗨]}{<i class="s-icon active0"><span class="raw">&#91;宣&#93;</span></i>}gi;
    $text =~ s{\[条\]|[▽]}{<i class="s-icon condition"><span class="raw">&#91;条&#93;</span></i>}gi;
    $text =~ s{\[選\]|[▼]}{<i class="s-icon selection"><span class="raw">&#91;選&#93;</span></i>}gi;
  } else {
    $text =~ s{\[常\]|[○◯〇]}{<i class="s-icon passive"><span class="raw">&#91;常&#93;</span></i>}gi;
    $text =~ s{\[準\]|[△]}{<i class="s-icon setup"><span class="raw">&#91;準&#93;</span></i>}gi;
    $text =~ s{\[主\]|[＞▶〆]}{<i class="s-icon major"><span class="raw">&#91;主&#93;</span></i>}gi;
    $text =~ s{\[補\]|[☆≫»]|&gt;&gt;}{<i class="s-icon minor"><span class="raw">&#91;補&#93;</span></i>}gi;
    $text =~ s{\[宣\]|[□☐☑🗨]}{<i class="s-icon active"><span class="raw">&#91;宣&#93;</span></i>}gi;
  }

  return $text;
}
sub checkArtsName {
  my $text = checkSkillName($_[0]);
  my $mark;
  while($text =~ s#^<i class="s-icon [^>]+?">.*?</i>##){
    $mark .= $&;
  }
  return $text, $mark;
}

### 戦闘特技の習得レベルセット --------------------------------------------------
sub setFeatsLvs {
  return deduplicate '1bat',@set::feats_lv,'S1','S2','S3','S4','S5';
}
sub setAcquiredFeatsLvs {
  my ($pc) = @_;
  my @output;
  if($pc->{lvBat}){
    push(@output, '1bat');
  }
  foreach (@set::feats_lv){
    (my $lv = $_) =~ s/^([0-9]+)[^0-9].*?$/$1/;
    next if $pc->{level} < $lv;
    push(@output, $_);
  }
  if($pc->{buildupAddFeats}){
    foreach (1 .. $pc->{buildupAddFeats}){
      push(@output, 'S'.$_);
    }
  }
  return deduplicate @output;
}

### 特技カテゴリ取得 --------------------------------------------------
sub getFeatCategoryByName {
  my $featName = shift;

  foreach (@data::combat_feats) {
    my @feat = @{$_};
    (my $category, my $requiredLevel, my $name) = @feat;
    return $category if $name eq $featName;
  }

  return '';
}

### 妖精魔法ランク --------------------------------------------------
sub fairyRank {
  my $lv = shift;
  my @elemental = @_;
  my $i = 0;
  $i += $_ foreach(@elemental);
  my %rank = (
    '4' => ['×','1','2','3','4','5','6','7','8','9','10','11','12','13','14','15'],
    '3' => ['×','×','×','4','5','6','8','9','10','12','13','14','15','15','15','15'],
    '6' => ['×','×','×','2&1','3&1','4&1','4&2','5&2','6&2','6&3','7&3','8&3','8&4','9&4','10&4','10&5'],
  );
  return $lv if !$rank{$i}[$lv] && $lv < 3;
  return $rank{$i}[$lv] || '×';
}

### 補正値記法の解釈 --------------------------------------------------
## 修正算
sub extractModifications {
  my %pc = %{shift;};

  my @modifications = ();

  sub extractModification {
    my $name = shift;
    my $note = shift;

    my %sttRegEx = (
      'A:increment' => '器(?:用度?)?増強',
      'B:increment' => '敏(?:捷度?)?増強',
      'C:increment' => '筋(?:力)?増強',
      'D:increment' => '生(?:命力)?増強',
      'E:increment' => '知力?増強',
      'F:increment' => '精(?:神力?)?増強',
      'A' => '器(?:用度?)?',
      'B' => '敏(?:捷度?)?',
      'C' => '筋力?',
      'D' => '生(?:命力)?',
      'E' => '知力?',
      'F' => '精(?:神力?)?',
      'vResist' => '生命抵抗(?:力(?:判定)?)?',
      'mResist' => '精神抵抗(?:力(?:判定)?)?',
      'hp' => '[HＨ][PＰ]',
      'mp' => '[MＭ][PＰ]',
      'eva' => '回避力?',
      'def' => '防(?:護点?)?',
      'mobility' => '移動力',
      'magicPower' => '魔力',
      'magicCast' => '(?:魔法)?行使(?:判定)?',
      'magicDamage' => '魔法のダメージ',
      'reqdWeapon' => '武器(?:必要筋力|必筋)上限'
    );
    my %modData;
    foreach my $key (keys %sttRegEx){
      if ($note =~ s/[\@＠]${sttRegEx{$key}}([＋+－-][0-9]+)//) {
        $modData{$key} = $1 =~ tr/＋－/+-/r;
      }
    }

    return {} if !%modData;

    $modData{name} = $name;
    return \%modData;
  }

  foreach (1 .. $pc{weaponNum}) {
    my $nameKey = "weapon${_}Name";
    my $noteKey = "weapon${_}Note";

    my $name = $pc{$nameKey} // '';
    my $note = $pc{$noteKey} // '';

    $name = $name ne '' ? $name : '武器';

    my %modification = %{extractModification($name, $note)};
    next unless %modification;

    push(@modifications, \%modification);
  }

  foreach (1 .. $pc{armourNum}) {
    my $nameKey = "armour${_}Name";
    my $noteKey = "armour${_}Note";

    my $name = $pc{$nameKey} // '';
    my $note = $pc{$noteKey} // '';

    $name = $name ne '' ? $name : '防具';

    my %modification = %{extractModification($name, $note)};
    next unless %modification;

    push(@modifications, \%modification);
  }

  foreach my $slot ('Head', 'Face', 'Ear', 'Neck', 'Back', 'HandR', 'HandL', 'Waist', 'Leg', 'Other', 'Other2', 'Other3', 'Other4') {
    for my $suffix ('', '_', '__') {
      my $nameKey = "accessory${slot}${suffix}Name";
      my $noteKey = "accessory${slot}${suffix}Note";

      if ($suffix ne '') {
        # 拡張枠は有効化されていなければ無視する

        my $addingKey = "accessory${slot}${suffix}";
        $addingKey =~ s/_$//;
        $addingKey .= 'Add';

        next unless $pc{$addingKey};
      }

      my $name = $pc{$nameKey} // '';
      my $note = $pc{$noteKey} // '';

      $name = $name ne '' ? $name : '装飾品';

      my %modification = %{extractModification($name, $note)};
      next unless %modification;

      push(@modifications, \%modification);
    }
  }

  foreach my $box (1 .. $pc{effectNum}){
    my $name = $pc{"effect${box}Name"} // '';
    foreach my $num (1 .. $pc{"effect${box}Num"}){
      my $key = "effect${box}-${num}";
      my $value = $pc{$key} // '';

      my %modification = %{extractModification($name, $value)};
      next unless %modification;

      push(@modifications, \%modification);
    }
  }

  # 所持品欄には複数のアイテムを改行区切りで記載するため、行ごとに
  # 補正を抽出する。同じ種類の補正が複数行にあってもそれぞれを集計し、
  # 「増強」は他の装備欄と同様に最大値だけが採用される。
  foreach my $item (split(/\R/, $pc{items} // '')) {
    my %modification = %{extractModification('所持品', $item)};
    push(@modifications, \%modification) if %modification;
  }

  return \@modifications;
}
## 差替値
sub extractReplaceStatuses {
  my %pc = %{shift;};

  my @replaceStatuses = ();

  sub extractReplaceStatus {
    my $name = shift;
    my $note = shift;

    my %sttRegEx = (
      'A' => '器(?:用度?)?',
      'B' => '敏(?:捷度?)?',
      'C' => '筋力?',
      'D' => '生(?:命力)?',
      'E' => '知力?',
      'F' => '精(?:神力?)?',
      'vResist' => '生命抵抗(?:力(?:判定)?)?',
      'mResist' => '精神抵抗(?:力(?:判定)?)?',
      'hp' => '[HＨ][PＰ]',
      'mp' => '[MＭ][PＰ]',
      'mobility' => '移動力',
    );
    my %modData;
    foreach my $key (keys %sttRegEx){
      if ($note =~ s/[\@＠]${sttRegEx{$key}}([0-9]+)//) {
        $modData{$key} = $1;
      }
    }

    return {} if !%modData;

    $modData{name} = $name;
    return \%modData;
  }

  foreach (1 .. $pc{weaponNum}) {
    my $nameKey = "weapon${_}Name";
    my $noteKey = "weapon${_}Note";

    my $name = $pc{$nameKey} // '';
    my $note = $pc{$noteKey} // '';

    $name = $name ne '' ? $name : '武器';

    my %replaceStatus = %{extractReplaceStatus($name, $note)};
    next unless %replaceStatus;

    push(@replaceStatuses, \%replaceStatus);
  }

  foreach (1 .. $pc{armourNum}) {
    my $nameKey = "armour${_}Name";
    my $noteKey = "armour${_}Note";

    my $name = $pc{$nameKey} // '';
    my $note = $pc{$noteKey} // '';

    $name = $name ne '' ? $name : '防具';

    my %replaceStatus = %{extractReplaceStatus($name, $note)};
    next unless %replaceStatus;

    push(@replaceStatuses, \%replaceStatus);
  }

  foreach my $slot ('Head', 'Face', 'Ear', 'Neck', 'Back', 'HandR', 'HandL', 'Waist', 'Leg', 'Other', 'Other2', 'Other3', 'Other4') {
    for my $suffix ('', '_', '__') {
      my $nameKey = "accessory${slot}${suffix}Name";
      my $noteKey = "accessory${slot}${suffix}Note";

      if ($suffix ne '') {
        # 拡張枠は有効化されていなければ無視する

        my $addingKey = "accessory${slot}${suffix}";
        $addingKey =~ s/_$//;
        $addingKey .= 'Add';

        next unless $pc{$addingKey};
      }

      my $name = $pc{$nameKey} // '';
      my $note = $pc{$noteKey} // '';

      $name = $name ne '' ? $name : '装飾品';

      my %replaceStatus = %{extractReplaceStatus($name, $note)};
      next unless %replaceStatus;

      push(@replaceStatuses, \%replaceStatus);
    }
  }

  foreach my $box (1 .. $pc{effectNum}){
    my $name = $pc{"effect${box}Name"} // '';
    foreach my $num (1 .. $pc{"effect${box}Num"}){
      my $key = "effect${box}-${num}";
      my $value = $pc{$key} // '';

      my %replaceStatus = %{extractReplaceStatus($name, $value)};
      next unless %replaceStatus;

      push(@replaceStatuses, \%replaceStatus);
    }
  }

  foreach my $item (split(/\R/, $pc{items} // '')) {
    my %replaceStatus = %{extractReplaceStatus('所持品', $item)};
    push(@replaceStatuses, \%replaceStatus) if %replaceStatus;
  }

  return \@replaceStatuses;
}

### 神聖魔法の短剣符の抽出 --------------------------------------------------
# (記号, 魔法名) のかたちで返す.
sub extractDivineMark {
  my $magicName = shift;

  if ($magicName =~ s/^([†‡])//) {
    return ($1, $magicName);
  }

  return (undef, $magicName);
}

### テキスト整形ルール --------------------------------------------------
## 複数行対応覧
our %multilineTargets = (
  ''  => '「容姿・経歴・その他メモ」「履歴（自由記入）」「所持品」「収支履歴」',
  'm' => '「特殊能力」「解説」',
  'i' => '「効果」「解説」',
  'a' => '「効果」「備考」「由来・逸話など」',
);
## 追加ルール
sub renderAddTextRule {
  my $html= <<~"HTML";
    <dl><dt>アイコン<dd data-dt-em="5">
      <dl><dt>魔法のアイテム<dd><code>[魔]</code>：<img class="i-icon" src="${set::icon_dir}item_magic.png"></dl>
      <dl><dt>刃武器        <dd><code>[刃]</code>：<img class="i-icon" src="${set::icon_dir}item_edge.png"></dl>
      <dl><dt>打撃武器      <dd><code>[打]</code>：<img class="i-icon" src="${set::icon_dir}item_blow.png"></dl>
      <dl><dt>地方特産品    <dd><code>[特]</code>：<img class="i-icon" src="${set::icon_dir}item_local.png"></dl>
  HTML
  if($::SW2_0){
    $html .= <<~"HTML";
      <dl><dt>流派装備  <dd><code>[流]</code>：<i class="i-icon" data-kind="流"><span class="raw">[流]</span></i></dl>
      <dl><dt>常時型    <dd><code>[常]</code>：<i class="s-icon passive  "><span class="raw">[常]</span></i></dl>
      <dl><dt>主動作型  <dd><code>[主]</code>：<i class="s-icon major0   "><span class="raw">[主]</span></i></dl>
      <dl><dt>補助動作型<dd><code>[補]</code>：<i class="s-icon minor0   "><span class="raw">[補]</span></i></dl>
      <dl><dt>宣言型    <dd><code>[宣]</code>：<i class="s-icon active0  "><span class="raw">[宣]</span></i></dl>
      <dl><dt>条件型    <dd><code>[条]</code>：<i class="s-icon condition"><span class="raw">[条]</span></i></dl>
      <dl><dt>条件選択型<dd><code>[選]</code>：<i class="s-icon selection"><span class="raw">[選]</span></i></dl>
    HTML
  }
  else {
    $html .= <<~"HTML";
      <dl><dt>流派アイテム<dd><code>[流]</code>：<img class="i-icon" src="${set::icon_dir}item_school.png"></dl>
      <dl><dt>アルフレイム大陸由来の流派アイテム<dd><code>[ア]</code>：<img class="i-icon" src="${set::icon_dir}item_school_a.png"></dl>
      <dl><dt>テラスティア大陸由来の流派アイテム<dd><code>[テ]</code>：<img class="i-icon" src="${set::icon_dir}item_school_t.png"></dl>
      <dl><dt>常時型    <dd><code>[常]</code>：<i class="s-icon passive"><span class="raw">[常]</span></i></dl>
      <dl><dt>戦闘準備型<dd><code>[準]</code>：<i class="s-icon setup  "><span class="raw">[準]</span></i></dl>
      <dl><dt>主動作型  <dd><code>[主]</code>：<i class="s-icon major  "><span class="raw">[主]</span></i></dl>
      <dl><dt>補助動作型<dd><code>[補]</code>：<i class="s-icon minor  "><span class="raw">[補]</span></i></dl>
      <dl><dt>宣言型    <dd><code>[宣]</code>：<i class="s-icon active "><span class="raw">[宣]</span></i></dl>
      <dl><dt>高揚の楽素<dd><code>[⤴]</code><code>[↑]</code>：<i class="s-icon uplift">⤴</i></dl>
      <dl><dt>鎮静の楽素<dd><code>[⤵]</code><code>[↓]</code>：<i class="s-icon calm">⤵</i></dl>
      <dl><dt>魅惑の楽素<dd><code>[♡]</code>：<i class="s-icon heart">♡</i></dl>
    HTML
  }
  return "</dl>".$html;
}
### バージョンアップデート --------------------------------------------------
sub upgradeData {
  my $data = $_[0];
  my $type = $_[1];
  if   ($type eq 'm'){ return upgradeMonsterData($data) }
  elsif($type eq 'i'){ return upgradeItemData($data) }
  elsif($type eq 'a'){ return upgradeArtsData($data) }
  else               { return upgradeCharaData($data) }
}
sub upgradeCharaData {
  my %pc = %{$_[0]};
  my $ver = $pc{ver};
  $ver =~ s/^([0-9]+)\.([0-9]+)\.([0-9]+)$/$1.$2$3/;
  delete $pc{updateMessage};
  if($pc{colorHeadBgA}) {
    ($pc{colorHeadBgH}, $pc{colorHeadBgS}, $pc{colorHeadBgL}) = rgbToHsl($pc{colorHeadBgR},$pc{colorHeadBgG},$pc{colorHeadBgB});
    ($pc{colorBaseBgH}, $pc{colorBaseBgS}, undef) = rgbToHsl($pc{colorBaseBgR},$pc{colorBaseBgG},$pc{colorBaseBgB});
    $pc{colorBaseBgS} = $pc{colorBaseBgS} * $pc{colorBaseBgA} * 10;
  }
  if($ver < 1.10){
    $pc{fairyContractEarth} = 1 if $pc{ftElemental} =~ /土|地/;
    $pc{fairyContractWater} = 1 if $pc{ftElemental} =~ /水|氷/;
    $pc{fairyContractFire } = 1 if $pc{ftElemental} =~ /火|炎/;
    $pc{fairyContractWind } = 1 if $pc{ftElemental} =~ /風|空/;
    $pc{fairyContractLight} = 1 if $pc{ftElemental} =~ /光/;
    $pc{fairyContractDark } = 1 if $pc{ftElemental} =~ /闇/;
  }
  if($ver < 1.11001){
    $pc{paletteUseBuff} = 1;
  }
  if($ver < 1.11004){
    $pc{armour1Name} = $pc{armourName};
    $pc{armour1Reqd} = $pc{armourReqd};
    $pc{armour1Eva}  = $pc{armourEva};
    $pc{armour1Def}  = $pc{armourDef};
    $pc{armour1Own}  = $pc{armourOwn};
    $pc{armour1Note} = $pc{armourNote};
    $pc{shield1Name} = $pc{shieldName};
    $pc{shield1Reqd} = $pc{shieldReqd};
    $pc{shield1Eva}  = $pc{shieldEva};
    $pc{shield1Def}  = $pc{shieldDef};
    $pc{shield1Own}  = $pc{shieldOwn};
    $pc{shield1Note} = $pc{shieldNote};
    $pc{defOther1Name} = $pc{defOtherName};
    $pc{defOther1Reqd} = $pc{defOtherReqd};
    $pc{defOther1Eva}  = $pc{defOtherEva};
    $pc{defOther1Def}  = $pc{defOtherDef};
    $pc{defOther1Note} = $pc{defOtherNote};
    $pc{defenseTotal1Eva} = $pc{defenseTotalAllEva};
    $pc{defenseTotal1Def} = $pc{defenseTotalAllDef};
    $pc{defTotal1CheckArmour1} = $pc{defTotal1CheckShield1} = $pc{defTotal1CheckDefOther1} = $pc{defTotal1CheckDefOther2} = $pc{defTotal1CheckDefOther3} = 1;
  }
  if($ver < 1.12022){
    $pc{updateMessage}{'ver.1.12.022'} = '「言語」欄が、セージ技能とバード技能による習得数をカウントする仕様になりました。<br>　このシートのデータは、自動的に、新仕様に合わせて項目を振り分けていますが、念の為、言語欄のチェックを推奨します。';
    foreach my $n (1 .. $pc{languageNum}){
      if($pc{race} =~ /人間/ && $pc{"language${n}"} =~ /地方語/){
        $pc{"language${n}Talk"} = $pc{"language${n}Talk"} ? 'auto' : '';
        $pc{"language${n}Read"} = $pc{"language${n}Read"} ? 'auto' : '';
        last;
      }
    }
    foreach my $n (1 .. $pc{languageNum}){
      if(($pc{lvDem} || $pc{lvGri}) && $pc{"language${n}"} =~ /魔法文明語/){
        $pc{"language${n}Read"} = $pc{"language${n}Read"} ? 'auto' : '';
      }
      if($pc{lvDem} && $pc{"language${n}"} =~ /魔神語/){
        $pc{"language${n}Talk"} = $pc{"language${n}Talk"} ? 'auto' : '';
      }
      if(($pc{lvSor} || $pc{lvCon}) && $pc{"language${n}"} =~ /魔法文明語/){
        $pc{"language${n}Talk"} = $pc{"language${n}Talk"} ? 'auto' : '';
        $pc{"language${n}Read"} = $pc{"language${n}Read"} ? 'auto' : '';
      }
      if(($pc{lvMag} || $pc{lvAlc}) && $pc{"language${n}"} =~ /魔動機文明語/){
        $pc{"language${n}Talk"} = $pc{"language${n}Talk"} ? 'auto' : '';
        $pc{"language${n}Read"} = $pc{"language${n}Read"} ? 'auto' : '';
      }
      if($pc{lvFai} && $pc{"language${n}"} =~ /妖精語/){
        $pc{"language${n}Talk"} = $pc{"language${n}Talk"} ? 'auto' : '';
        $pc{"language${n}Read"} = $pc{"language${n}Read"} ? 'auto' : '';
      }
    }
    my $bard = 0;
    foreach my $n (reverse 1 .. $pc{languageNum}){
      last if $bard >= $pc{lvBar};
      if($pc{"language${n}Talk"} == 1){ $pc{"language${n}Talk"} = 'Bar'; $bard++; }
    }
    my $sage = 0;
    foreach my $n (reverse 1 .. $pc{languageNum}){
      last if $sage >= $pc{lvSag};
      if($pc{"language${n}Talk"} == 1){ $pc{"language${n}Talk"} = 'Sag'; $sage++; }
      last if $sage >= $pc{lvSag};
      if($pc{"language${n}Read"} == 1){ $pc{"language${n}Read"} = 'Sag'; $sage++; }
    }
    foreach my $n (1 .. $pc{languageNum}){
      if($pc{"language${n}Talk"} == 1){ $pc{"language${n}Talk"} = 'auto'; }
      if($pc{"language${n}Read"} == 1){ $pc{"language${n}Read"} = 'auto'; }
    }
  }
  if($ver < 1.13002){
    ($pc{characterName},$pc{characterNameRuby}) = split(':', $pc{characterName});
    ($pc{aka},$pc{akaRuby}) = split(':', $pc{aka});
  }
  if($ver < 1.15003){
    foreach my $i (0 .. $pc{historyNum}){
      $pc{historyExpTotal} += s_eval($pc{"history${i}Exp"});
      $pc{historyMoneyTotal} += s_eval($pc{"history${i}Money"});

      if   ($pc{"history${i}HonorType"} eq 'barbaros'){ $pc{historyHonorBarbarosTotal} += s_eval($pc{"history${i}Honor"}); }
      elsif($pc{"history${i}HonorType"} eq 'dragon'  ){ $pc{historyHonorDragonTotal}   += s_eval($pc{"history${i}Honor"}); }
      else {
        $pc{historyHonorTotal} += s_eval($pc{"history${i}Honor"});
      }
    }
    $pc{historyGrowTotal} = $pc{sttPreGrowA}  + $pc{sttPreGrowB}  + $pc{sttPreGrowC}  + $pc{sttPreGrowD}  + $pc{sttPreGrowE}  + $pc{sttPreGrowF}
                            + $pc{sttHistGrowA} + $pc{sttHistGrowB} + $pc{sttHistGrowC} + $pc{sttHistGrowD} + $pc{sttHistGrowE} + $pc{sttHistGrowF};
  }
  if($ver < 1.15009){
    foreach my $i (1 .. $pc{lvWar}){
      $pc{'craftCommand'.$i} =~ s/濤/涛/g;
      $pc{'craftCommand'.$i} =~ s/^軍師の知略$/陣率：軍師の知略/g;
      $pc{packWarAgi} = $pc{lvWar} + $pc{bonusAgi};
      $pc{packWarInt} = $pc{lvWar} + $pc{bonusInt};
    }
    if($pc{lvSor} && $pc{lvCon}){
      $pc{lvWiz} = max($pc{lvSor},$pc{lvCon});
      $pc{magicPowerWiz} = max($pc{magicPowerSor},$pc{magicPowerCon});
      $pc{magicPowerOwnWiz} = ($pc{magicPowerOwnSor} && $pc{magicPowerOwnCon}) ? 1 : 0;
    }
    else { $pc{lvWiz} = 0; }
  }
  if($ver < 1.16013){
    $pc{historyMoneyTotal} = $pc{hisotryMoneyTotal};
  }
  if($ver < 1.17014){
    $pc{updateMessage}{'ver.1.17.014'} = 'ルールブックに合わせ、<br>「性別」「年齢」の並びを「年齢」「性別」の順に変更、<br>「作成レギュレーション」「セッション履歴」における項目の並びを<br>「経験点・名誉点・所持金（ガメル）」から、<br>「経験点・所持金（ガメル）・名誉点」に変更しました。<br>記入の際はご注意ください。';
  }
  if($ver < 1.20109){
    $pc{packWarIntAdd} -= 1 if $pc{packWarIntAdd} > 0;
    $pc{packWarIntAuto} = 1;
  }
  if($ver < 1.22010){
    $pc{updateMessage}{'ver.1.22.010'} = '追加種族「スプリガン」を考慮し、防具欄の仕様を変更しました。<br>鎧や盾を複数記入できるようになった代わりに、金属鎧や非金属鎧などのカテゴリを選択する必要があります。<br>（既存のキャラクターシートについては、ある程度は自動で金属／非金属を振り分けました）';
    $pc{armour1Category}
      = $pc{masteryMetalArmour} ? '金属鎧'
      : $pc{masteryNonMetalArmour} ? '非金属鎧'
      : $pc{armour1Name} =~ /(スプリント|プレート|スーツ|ラメラー)アーマー|チェインメイル|堅忍鎧|魔壮鎧|スティールガード|コート・?オブ・?プレート|フォートレス/ ? '金属鎧'
      : $pc{armour1Name} =~ /(クロース|ブレスト)アーマー|ポイントガード|(ソフト|ハード)レザー|(マナ|アラミド|ミラージュ|サー)コート|ミラージュパッド|布鎧|のローブ|コンバット.*スーツ|ボーンベスト/ ? '非金属鎧'
      : '';
    my $num = 1;
    foreach('shield1','defOther1','defOther2','defOther3'){
      if ( $pc{$_.'Name'}
        || $pc{$_.'Reqd'}
        || $pc{$_.'Eva'}
        || $pc{$_.'Def'}
        || $pc{$_.'Own'}
        || $pc{$_.'Note'}
      ){
        $num++;
        $pc{"armour${num}Name"} = $pc{$_.'Name'};
        $pc{"armour${num}Category"} = $_ eq 'shield1' ? '盾' : 'その他';
        $pc{"armour${num}Reqd"} = $pc{$_.'Reqd'};
        $pc{"armour${num}Eva"}  = $pc{$_.'Eva'};
        $pc{"armour${num}Def"}  = $pc{$_.'Def'};
        $pc{"armour${num}Own"}  = $pc{$_.'Own'};
        $pc{"armour${num}Note"} = $pc{$_.'Note'};
        foreach my $i(1..3){ $pc{"defTotal${i}CheckArmour${num}"} = $pc{'defTotal'.$i.'Check'.ucfirst($_)}; }
      }
    }
    $pc{armourNum} = $num;
  }
  if($ver < 1.23000){
    $pc{raceAbilitySelect1} = $pc{raceAbilityLv6}  =~ s/^［|］$//gr;
    $pc{raceAbilitySelect2} = $pc{raceAbilityLv11} =~ s/^［|］$//gr;
    $pc{raceAbilitySelect3} = $pc{raceAbilityLv16} =~ s/^［|］$//gr;
    if($pc{race} eq 'ルーンフォーク（戦闘用ルーンフォーク）'){ $pc{race} = 'ルーンフォーク（戦闘型ルーンフォーク）' }
  }
  if($ver < 1.24011){
    $pc{'craftEnhance'.$_} =~ s/^ヴジャドーアイ$/ヴジャトーアイ/ foreach (16..17);
  }
  if($ver < 1.24024){
    if($pc{money}   =~ /^(?:自動|auto)$/i){ $pc{moneyAuto  } = 1; $pc{money  } = commify $pc{moneyTotal}; }
    if($pc{deposit} =~ /^(?:自動|auto)$/i){ $pc{depositAuto} = 1; $pc{deposit} = commify($pc{depositTotal}).'／'.commify($pc{debtTotal}); }
  }
  if($ver < 1.25008){
    foreach(1..3){
      foreach my $num (1..$pc{armourNum}){
        if($pc{"defTotal${_}CheckArmour${num}"}){
          $pc{"evasionClass$_"} = $pc{evasionClass};
          $pc{defenseNum} = $_;
          last;
        }
      }
    }
    if($pc{evasionClass} && !$pc{evasionClass1}.$pc{evasionClass2}.$pc{evasionClass3}){
      $pc{evasionClass1} = $pc{evasionClass};
    }
    if($pc{defenseNum} < 2){ $pc{defenseNum} = 2 }
  }
  if($ver < 1.25010){
    $pc{mobilityLimited} = $pc{mobilityTotal} if $pc{mobilityLimited} > $pc{mobilityTotal};
  }
  if($ver < 1.25015){
    foreach my $num (1 .. $pc{weaponNum}) {
      $pc{"weapon${num}Category"} = 'その他' if $pc{"weapon${num}Category"} eq '盾';
    }
  }
  if($ver < 1.25016){
    if(!$::SW2_0) {
      $pc{race} = 'ドレイク' if $pc{race} eq 'ドレイク（ナイト）';
      $pc{race} = 'ドレイクブロークン' if $pc{race} eq 'ドレイク（ブロークン）';
    }
  }
  if($ver < 1.27004){
    if($pc{lvSam} || $pc{lvNin} || $pc{lvJuj} || $pc{lvFug}){
      $pc{unlockRyugai} = 1;
    }
  }
  if($ver < 1.27013){
    if($pc{lvDar}){
      $pc{updateMessage}{'ver.1.27.013'} = '操気【剛力弾】を自動計算するようにしました。<br>既に手動で加算している場合、二重加算になってしまうため、修正してください。';
    }
  }
  if($ver < 1.28003){
    if($pc{unlockAbove16} || $pc{lvGri} || $pc{lvMys} || $pc{lvArt} || $pc{lvAri}){
      $pc{unlockZeroData} = 1;
    }
    if($pc{lvBat} || $pc{lvDru} || $pc{lvAby} || $pc{lvGeo}){
      $pc{unlockFiveData} = 1;
    }
    foreach(keys %pc){
      if($_ =~ /^seekerAbility(.+?)$/){
        $pc{"seekerSkill".$1} = $pc{$_};
      }
    }
    if($pc{lvSeeker}){
      foreach(1..5){ $pc{"combatFeatsLvS${_}"} = $pc{"combatFeatsLv".($_ + 15)} }
    }
  }
  if($ver < 1.28010){
    foreach('freeNote','freeHistory','cashbook'){
      $pc{$_} =~ s/(^|&lt;br&gt;)\[↓\]/\[v\]/g;
    }
  }
  if($ver < 1.29002){
    foreach(1 .. $pc{lvBib}){
      if   ($pc{"magicBibliomancy$_"} =~ s/スパティウム＝オルクス/スパティウム＝オクルス/) { next; }
      elsif($pc{"magicBibliomancy$_"} =~ s/ネブラ＝ウェネーヌムス/ネブラ＝ウェネースムス/) { next; }
    }
    foreach(1 .. $pc{bibliomancyTemporaryNum}){
      if   ($pc{"magicBibliomancyTemporary$_"} =~ s/スパティウム＝オルクス/スパティウム＝オクルス/) { next; }
      elsif($pc{"magicBibliomancyTemporary$_"} =~ s/ネブラ＝ウェネーヌムス/ネブラ＝ウェネースムス/) { next; }
    }
  }
  if($ver < 2){
    $pc{defenseTotalNum} //= $pc{defenseNum};
    $pc{effectNum} //= $pc{effectBoxNum};
  }
  if($ver < 2.01001){
    foreach (1 .. $pc{weaponNum}){
      $pc{'weapon'.$_.'Note'} =~ s/[@＠]魔動義体[:：]/#/g;
    }
    foreach (1 .. $pc{defenseTotalNum}){
      $pc{'defenseTotal'.$_.'Note'} =~ s/[@＠]魔動義体[:：]/#/g;
    }
  }
  $pc{lasttimever} = $pc{ver};
  $pc{ver} = $main::ver;
  return %pc;
}
sub upgradeMonsterData {
  my %pc = %{$_[0]};
  my $ver = $pc{ver};
  $ver =~ s/^([0-9]+)\.([0-9]+)\.([0-9]+)$/$1.$2$3/;
  delete $pc{updateMessage};

  if($ver < 1.26000){
    $pc{partsManualInput} = 1;
  }
  if($ver < 1.28010){
    foreach('skills','description'){
      $pc{$_} =~ s/(^|&lt;br&gt;)\[↓\]/\[v\]/g;
    }
  }

  $pc{lasttimever} = $pc{ver};
  $pc{ver} = $main::ver;
  return %pc;
}
### アイテムシート --------------------------------------------------
require "$::core_dir/lib/data-record-list.pl";
my $itemRecords = data::record_list->new(
  key => 'item',
  label => 'アイテム',
  nameField => 'itemName',
  titleField => 'pageTitle',
  fields => qr/\A(?:
    itemName(?:Ruby)? | price | reputation | shape | category | age | summary | effects
    | magic | icon(?:Magic|Local|School[AT]?)
    | (?:weapon|armour)(?:Num|[0-9]+[A-Za-z]+)
  )\z/x,
);

sub itemRecordList { return $itemRecords; }

sub selectItemData { return $itemRecords->select(@_); }
sub itemSheetName { return $itemRecords->sheetName(@_); }
my $recordListDisplaySeparator = '␞';
my $recordListSeparator = '␟';
my $recordListSeparators = qr/[\Q$recordListDisplaySeparator$recordListSeparator\E]/;
my $recordListSeparatorCodes = join '|', map { ord($_) } $recordListDisplaySeparator, $recordListSeparator;
my $recordListSeparatorEntity = qr/&#($recordListSeparatorCodes);/;
sub escapeRecordListSeparators {
  return $_[0] =~ s/($recordListSeparators)/'&#'.ord($1).';'/ger;
}
sub unescapeRecordListSeparators {
  return $_[0] =~ s/$recordListSeparatorEntity/chr($1)/ger;
}
sub joinRecordListValues {
  return join $recordListSeparator, map { escapeRecordListSeparators(escapeThanSign($_)) } @_;
}
sub limitRecordListCount {
  splice @_, 100 if @_ > 100;
  return @_;
}
sub splitRecordListValues {
  my $field = shift // '';
  return map { unescapeRecordListSeparators($_) }
    split /\Q$recordListSeparator\E/, $field, -1;
}
sub compileRecordListSearch {
  my ($query, %options) = @_;
  my $encoded = escapeRecordListSeparators($query);
  my $pattern = $options{ignoreCase} ? qr/\Q$query\E/i : qr/\Q$query\E/;
  my $encodedPattern = $options{ignoreCase} ? qr/\Q$encoded\E/i : qr/\Q$encoded\E/;
  return sub {
    my $field = shift // '';
    return 0 unless $field =~ $encodedPattern;
    return 1 unless $field =~ $recordListSeparatorEntity;
    # 文字参照がある欄は、途中の文字列への誤一致を避けるため復元して再照合する。
    return any { unescapeRecordListSeparators($_) =~ $pattern } split /$recordListSeparators/, $field, -1;
  };
}
sub formatRecordListNames {
  my ($displayName, $hasPageTitle, @names) = @_;
  $displayName = normalizeListName($displayName, undef, 108);
  @names = map { normalizeListName($_, undef, 108) } @names;

  # 検索用の名前と山括弧の表記をそろえてから重複を除く。
  unshift @names, escapeThanSign($displayName) unless $hasPageTitle;
  @names = limitRecordListCount(deduplicate(grep { length } @names));

  my $field = joinRecordListValues(@names);
  # 先頭の名称が空欄のときも、空の表示名を検索用の名称と分ける。
  return joinRecordListValues($displayName).$recordListDisplaySeparator.$field
    if $hasPageTitle || ($displayName eq '' && @names);
  return $field;
}

sub splitRecordListNames {
  my ($display, @names) = splitRecordListDisplayValues(@_);
  return (undef, '', @names) if defined($display) && $display eq '' && @names;
  return ($display, @names);
}
sub splitRecordListDisplayField {
  my $field = shift // '';
  my ($display, $values) = split /\Q$recordListDisplaySeparator\E/, $field, 2;
  return defined($values) ? ($display, $values) : (undef, $field);
}
sub splitRecordListDisplayValues {
  my ($display, $values) = splitRecordListDisplayField(@_);
  $display = unescapeRecordListSeparators($display) if defined $display;
  return ($display, splitRecordListValues($values));
}
sub splitItemListCategoryLabels {
  return map { [deduplicate(split ' ', $_)] } @_;
}
# 重複除去済みのラベルを比較し、一致したときは先頭の順序を使う。
sub commonItemListCategoryLabels {
  my ($first, @others) = @_;
  return $first unless @others;
  my %labels = map { $_ => 1 } @$first;
  foreach my $other (@others){
    return undef if @$other != @$first || grep { !exists $labels{$_} } @$other;
  }
  return $first;
}
sub itemListDisplayCategory {
  my ($commonLabels, @labelsByItem) = @_;
  return join ' ', @$commonLabels if defined $commonLabels;

  my @baseOrder;
  my @categoriesByItem;
  foreach my $labels (@labelsByItem){
    my %labelsByCategory;
    foreach my $label (@$labels){
      my $base = $label =~ s/\A(〈[^〈〉\s]+〉)(?:[BA]|SS?)\z/$1/ir;
      push @baseOrder, $base if !@categoriesByItem && !exists $labelsByCategory{$base};
      push @{$labelsByCategory{$base}}, $label;
    }
    push @categoriesByItem, \%labelsByCategory;
  }

  return 'さまざま' if grep { keys(%$_) != @baseOrder } @categoriesByItem;
  my @display;
  foreach my $base (@baseOrder){
    return 'さまざま' if grep { !exists $_->{$base} } @categoriesByItem;
    my $labels = commonItemListCategoryLabels(map { $_->{$base} } @categoriesByItem);
    push @display, defined($labels) ? @$labels : $base;
  }
  return join ' ', @display;
}

sub formatItemListCategories {
  my ($display, @categories) = @_;
  $display = truncateListText($display, 50);
  @categories = limitRecordListCount(deduplicate(grep { length } map { truncateListText($_, 50) } @categories));
  return joinRecordListValues($display).$recordListDisplaySeparator.joinRecordListValues(@categories);
}

sub formatItemListAges {
  my @ages = limitRecordListCount(deduplicate(grep { length } map { normalizeListText($_, 25) } @_));
  return joinRecordListValues(@ages);
}

sub upgradeItemData {
  my %pc = %{$_[0]};
  my $ver = $pc{ver};
  $ver =~ s/^([0-9]+)\.([0-9]+)\.([0-9]+)$/$1.$2$3/;
  delete $pc{updateMessage};

  if($ver < 1.22011){
    $pc{weaponNum} = $pc{armourNum} = 0;
    foreach (1 .. 3){
      if ( $pc{'weapon'.$_.'Usage'}
        || $pc{'weapon'.$_.'Reqd'}
        || $pc{'weapon'.$_.'Acc'}
        || $pc{'weapon'.$_.'Rate'}
        || $pc{'weapon'.$_.'Crit'}
        || $pc{'weapon'.$_.'Dmg'}
        || $pc{'weapon'.$_.'Note'}
      ){
        $pc{weaponNum}++;
      }
      if ( $pc{'armour'.$_.'Usage'}
        || $pc{'armour'.$_.'Reqd'}
        || $pc{'armour'.$_.'Eva'}
        || $pc{'armour'.$_.'Def'}
        || $pc{'armour'.$_.'Note'}
      ){
        $pc{armourNum}++;
      }
    }
  }
  if($ver < 1.27003){
    if($pc{age} eq '魔法文明'){ $pc{age} = '古代魔法文明' }
  }
  if($ver < 1.27009){
    $pc{iconMagic} = $pc{magic};
  }
  if($ver < 1.28010){
    foreach('effects','description'){
      $pc{$_} =~ s/(^|&lt;br&gt;)\[↓\]/\[v\]/g;
    }
  }

  $pc{lasttimever} = $pc{ver};
  $pc{ver} = $main::ver;
  return %pc;
}
### 魔法シート --------------------------------------------------
my $magicRecords = data::record_list->new(
  key => 'magic',
  label => '魔法',
  nameField => 'magicName',
  titleField => 'magicPageTitle',
  fields => qr/\Amagic(?:
    Name | Level | Summary | Effect | ActionType(?:Passive|Major|Minor|Active|Setup)
    | Data(?:Num|[0-9]+(?:Label|Value))
  )\z/x,
);

sub magicRecordList { return $magicRecords; }

sub selectMagicData {
  my ($magic, $message) = $magicRecords->select(@_);
  $magic->{artsName} = $magic->{magicName} if $magic;
  return ($magic, $message);
}

sub magicListSubcategory {
  my ($data) = @_;
  my $class = normalizeListText($data->{magicClass}, 26);
  my @levels = map {
    normalizeListText($data->{"${_}magicLevel"})
  } $magicRecords->prefixes($data);
  @levels = aggregateMagicListLevels($data->{forbidden} // '', @levels) if @levels > 1;
  @levels = map {
    my ($number) = parseMagicListLevel($_);
    defined($number) ? $_ : truncateListText($_, 6);
  } @levels;
  # 入力された全角スラッシュを、小分類内の区切りと区別する。
  ($class, @levels) = map { escapeThanSign($_) =~ s/／/&#65295;/gr } $class, @levels;

  my $remaining = 512;
  my @kept;
  foreach my $level (deduplicate(@levels)){
    my $length = length($level) + (@kept ? 1 : 0); # レベル間の区切りを含める。
    last if $length > $remaining;
    push @kept, $level;
    $remaining -= $length;
  }
  push @kept, '小魔法' if $data->{magicMinor};
  return join '／', $class, @kept;
}

sub parseMagicListLevel {
  my ($level) = @_;
  my $number = $level =~ tr/０-９/0-9/r;
  return unless $number =~ /\A([0-9]+)(?:\s*[-－～〜]\s*([0-9]+))?\z/;
  return ($number, $1, $2);
}

sub aggregateMagicListLevels {
  my ($forbidden, @levels) = @_;
  my $showNonNumericLevels = $forbidden eq '' || $forbidden eq 'battle';

  my (@bounds, @displayLevels);
  foreach my $level (sort { $a cmp $b } deduplicate(grep { length } @levels)){
    my (undef, $start, $end) = parseMagicListLevel($level);
    if(defined $start){
      push @bounds, $start;
      push @bounds, $end if defined $end;
    }
    elsif($showNonNumericLevels){ push @displayLevels, $level; }
  }
  if(@bounds){
    # 桁数の多い値も、指数表記への変換や丸めをせずに比較する。
    s/\A0+(?=[0-9])// foreach @bounds;
    @bounds = sort { length($a) <=> length($b) || $a cmp $b } @bounds;
    my ($min, $max) = @bounds[0, -1];
    unshift @displayLevels, $min eq $max ? $min : "$min～$max";
  }

  return @displayLevels;
}

sub upgradeArtsData {
  my %pc = %{$_[0]};
  my $ver = $pc{ver};
  $ver =~ s/^([0-9]+)\.([0-9]+)\.([0-9]+)$/$1.$2$3/;
  delete $pc{updateMessage};

  if($ver < 1.20000){
    foreach my $num (1..$pc{schoolArtsNum}){
      $pc{"schoolArts${num}Type"} = $pc{"schoolArts${num}Base"};
    }
  }
  if($ver < 1.28010){
    foreach(
      'magicEffect',
      'magicDescription',
      'godSymbol',
      'godDeity',
      'godNote',
      'godMagic2Effect',
      'godMagic4Effect',
      'godMagic7Effect',
      'godMagic10Effect',
      'godMagic13Effect',
      'godQnA',
      'schoolNote',
      'schoolItemNote',
      'schoolArtsNote',
      'schoolMagicNote',
      'schoolQnA',
    ){
      $pc{$_} =~ s/(^|&lt;br&gt;)\[↓\]/\[v\]/g;
    }
  }
  if($ver < 2.01016){
    require $::core_dir.'/lib/sw2/data-arts.pl';
    data::arts::upgrade(\%pc);
    data::arts::clearLegacy(\%pc);
  }

  $pc{lasttimever} = $pc{ver};
  $pc{ver} = $main::ver;
  return %pc;
}

sub convertStt {
  my $value = shift;
  if($value eq ''){ return '' }
  if($value =~ /[^0-9,\+\-\*\/\%\(\) ]/){ return $value }
  my $v = s_eval($value);
  return "$v/$v";
}

sub isEmptyValue {
  my $value = shift;
  return defined($value) && $value ne '' && $value !~ /^[-ー－―]$/ ? 0 : 1;
}

1;
