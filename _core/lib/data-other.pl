################## その他データ共通処理 ##################
use strict;
use utf8;

package data::other;

require $::core_dir . '/lib/data-record-list.pl';

### 複数レコードの保存項目 --------------------------------------------------
# 並べ替えや個別表示のときに、レコードと一緒に移すキーを指定する。
my $records = data::record_list->new(
  key => 'other',
  label => 'データ',
  nameField => 'dataName',
  titleField => 'pageTitle',
  fields => qr/\A(?:note|data(?:Name|Custom|LabelSet|Num|[0-9]+(?:Label|Value|Source)))\z/,
);

sub recordList { return $records; }

### 保存済みの可変項目 --------------------------------------------------
sub rows {
  my ($pc, $prefix, $preset) = @_;
  my $field = "${prefix}data";
  my $count = $pc->{"${field}Num"} // '0';
  my @positions;
  if($count =~ /\A[0-9]+\z/){
    if($count <= keys %$pc){
      @positions = 1 .. $count;
    }
    else {
      # 空欄は保存されないため、行数が保存キー数を超えるときは実在する欄だけを読む。
      my %present;
      foreach my $key (keys %$pc){
        my ($position) = $key =~ /\A\Q$field\E([1-9][0-9]*)(?:Label|Value|Source)\z/;
        $present{$position} = 1 if defined($position) && $position <= $count;
      }
      @positions = sort { $a <=> $b } keys %present;
    }
  }
  my @rows = map {
    my $source = $pc->{"$field${_}Source"} // '';
    +{
      LABEL => $pc->{"$field${_}Label"} // '',
      VALUE => $pc->{"$field${_}Value"} // '',
      SOURCE => $source =~ /\A(?:auto|manual)\z/ ? $source : 'saved',
    }
  } @positions;
  return @rows if $pc->{"${field}Custom"};

  # 固定ラベルのときは名前で値を対応させ、現在の分類の項目順に揃える。
  my %rowsByLabel = map { $_->{LABEL} => $_ } reverse @rows;
  return map { $rowsByLabel{$_} // { LABEL => $_, VALUE => '', SOURCE => '' } }
    @$preset;
}

### 一覧の小分類 --------------------------------------------------
sub listSubcategoryValues {
  return main::limitRecordListCount(
    map { main::escapeThanSign(main::normalizeListText($_, 40)) } @_
  );
}

sub formatListSubcategories {
  return join '／', listSubcategoryValues(@_);
}

sub itemListSubcategoryField {
  my ($pc, $prefixes, $rowsOf, $classification, $fallback) = @_;
  # 自由記入では項目の位置が変わるため、種別をラベル名で探す。
  my @types = map {
    my ($row) = grep { main::trim($_->{LABEL}) eq '種別' && main::trim($_->{VALUE}) ne '' } $rowsOf->($pc, $_);
    $row ? $row->{VALUE} : '';
  } @$prefixes;
  my @search = listSubcategoryValues($classification, map { length($_) ? $_ : $fallback } @types);
  my $firstType = main::normalizeListText($types[0]);
  return join('／', @search) unless grep { main::normalizeListText($_) ne $firstType } @types;

  # 表示と各検索語を、レコード名と同じ形式で保存する。
  return main::formatRecordListDisplay(formatListSubcategories($classification, 'さまざま'), @search);
}

1;
