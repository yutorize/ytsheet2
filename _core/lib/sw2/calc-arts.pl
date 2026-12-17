################## データ保存 ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";

require $::core_dir.'/lib/sw2/data-arts.pl';

sub dataCalc {
  my %pc = %{$_[0]};
  if($pc{ver}){
    %pc = upgradeArtsData(\%pc);
  }

  #### カテゴリの全角半角変換 --------------------------------------------------
  $pc{category} =~ tr/ａ-ｚＡ-Ｚ/a-zA-Z/;
  my $category = ($pc{category} // '') =~ /\A(?:magic|god|school|skill)\z/ ? $pc{category} : '';
  # 一覧復元では、過去に保存された規定外のカテゴリを空欄として扱う。
  if($category eq '' && ($::in{mode} // '') =~ /\A(?:make|save)\z/){
    error('400:魔法シートのカテゴリを選択してください。');
  }

  my $records = magicRecordList();
  my $saving = ($::in{mode} // '') =~ /\A(?:make|save)\z/;
  if(my $formError = $records->normalizeForm(\%pc, allowInvalidIds => $category ne 'magic', requireLinkIds => $saving && $category eq 'magic')){
    error($formError);
  }
  my @magicPrefixes = $records->prefixes(\%pc);
  my $magicNum = @magicPrefixes;
  if($category eq 'magic'){
    $pc{magicNum} = $magicNum;
  }
  elsif($magicNum == 1 && ($pc{magicOrder} // '1') eq '1' && ($pc{magicLastNumber} // 1) == 1){
    # 他のカテゴリでは、既存の魔法一覧がある場合だけその採番を保持する。
    delete @pc{qw/magicNum magicOrder magicLastNumber/};
  }
  delete @pc{qw/magicPageTitle pageSummary/} if $magicNum == 1;
  my %NL;

  if($category eq 'magic'){
    $NL{name} = $records->sheetName(\%pc);
    if($magicNum == 1){
      $NL{summary} = $pc{magicClass} =~ /^(?:呪印|貴格|城識)$/
        ? substr($pc{magicEffect}, 0, 35).'..'
        : $pc{magicSummary};
    }
  }
  elsif($category eq 'god'){
    $NL{name} = $pc{godName} // '';
    $NL{aka}  = $pc{godAka} // '';
    $NL{sub} = ($pc{godClass}||'―') . '／' . ($pc{godRank}||'―') . '／' . ($pc{godArea}||'―');
    $NL{summary} = $pc{godDeity};
  }
  elsif($category eq 'school'){
    $NL{name} = $pc{schoolName};
    $NL{sub} = ($pc{schoolArea}||'―');
    $NL{summary} = $pc{schoolNote};
  }
  elsif($category eq 'skill'){
    $NL{name} = $pc{skillName};
    $NL{summary} = $pc{skillRankB_summary};
  }
  $pc{artsName} = $NL{aka} ? "“$NL{aka}”$NL{name}" : $NL{name};

  #### 改行を<br>に変換 --------------------------------------------------
  convertNewlinesToBrTag(\%pc,
    qw/pageSummary magicDescription
    godSymbol godDeity godNote godQnA
    schoolNote schoolItemNote schoolArtsNote schoolMagicNote schoolQnA
    skillRankB_effect skillRankA_effect skillRankS_effect skillRankSS_effect
    /,
    ( map { "${_}magicEffect"       } @magicPrefixes ),
    ( map { "godMagic${_}Effect"    } 2,4,7,10,13 ),
    ( map { "schoolArts${_}Effect"  } 1..$pc{schoolArtsNum} ),
    ( map { "schoolMagic${_}Effect" } 1..$pc{schoolMagicNum} ),
    ( map { "skillRank${_}_effect"  } qw/B A S SS/ ),
  );

  #### 保存処理でなければここまで --------------------------------------------------
  if(!$::mode_save){ return %pc; }

  #### エスケープ --------------------------------------------------
  $pc{$_} = escapePcData($pc{$_}) foreach (keys %pc);
  $NL{$_} = escapePcData($NL{$_}) foreach (keys %NL);
  $pc{tags} = normalizeHashtags($pc{tags});

  ### updatedLine --------------------------------------------------
  $NL{author}  = normalizeListText($pc{author}, 25);
  $NL{summary} = $category eq 'magic' && $magicNum > 1
    ? formatListPageSummary($pc{pageSummary}, $pc{forbidden})
    : normalizeListText($NL{summary}, 35);

  if($category eq 'magic'){
    $NL{sub} = magicListSubcategory(\%pc);
    my @names;
    if($magicNum > 1 && ($pc{forbidden} eq '' || $pc{forbidden} eq 'battle')){
      @names = map { $pc{"${_}magicName"} } @magicPrefixes;
    }
    $NL{name} = formatRecordListNames($NL{name}, defined($records->sheetTitle(\%pc)), @names);
  }
  else {
    $NL{name} = normalizeListName($NL{name}, $NL{aka}, 108);
    $NL{sub}  = normalizeListText($NL{sub}, 40);
  }

  $::updatedLine = join('<>',
    $pc{id}, $::file, $pc{birthTime}, $::now,
    $NL{name}, $NL{author}, $category, $NL{sub}, $NL{summary},
    setUpdatatLineImage(\%pc), formatListTags($pc{tags}), ($pc{hide} ? 1 : ''),
  ).'<>';

  return %pc;
}

1;
