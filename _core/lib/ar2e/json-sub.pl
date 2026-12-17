################## JSONデータ追加 ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";

sub addJsonData {
  my %pc = %{ $_[0] };
  my $type = $_[1];

  ### その他データ --------------------------------------------------
  if($type eq 'd'){
    require $::core_dir . '/lib/ar2e/data-other.pl';
    my $records = data::ar2e_other::recordList();
    if(defined(my $linkId = $::in{record})){
      my ($record, $message) = $records->select(\%pc, $linkId);
      error($message) unless $record;
      %pc = %$record;
      $pc{sheetURL} = sheetURLWithRecord($pc{sheetURL}, $linkId) if $pc{sheetURL};
    }
    delete $pc{pageSummary} if $records->count(\%pc) == 1;
    $pc{name} = $records->sheetName(\%pc);
    return \%pc;
  }

  ### ギルド --------------------------------------------------
  if($type eq 'g'){
    $pc{name} = $pc{unitName};
    return \%pc;
  }
  ### エネミー --------------------------------------------------
  elsif($type eq 'e'){
    $pc{name} = $pc{enemyName};
  }
  else {
    ## 誓約
    my @geises;
    foreach my $num (1..$pc{geisNum}){
      if($pc{"geis${num}Name"}){
        push(@geises, $pc{"geis${num}Name"});
      }
    }
    ## 簡易プロフィール
    my $base  = "性別:$pc{gender}　年齢:$pc{age}\n種族:$pc{race}";
    my $class = "メインクラス:$pc{classMain}　サポートクラス:$pc{classSupport}\n　称号クラス:$pc{classTitle}";
    my $geis  = (@geises ? '誓約:'.join('／', @geises) : '');

    $pc{sheetDescriptionS} = $base."\n".$class."\n";
    $pc{sheetDescriptionM} = $base."\n".$class."\n".($geis?"\n$geis":'');
  }

  ## ユニット（コマ）用ステータス
  $pc{unitStatus} = createUnitStatus(\%pc);

  return \%pc;
}

1;
