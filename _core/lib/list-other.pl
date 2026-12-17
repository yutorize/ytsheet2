################## その他データ一覧 ##################
use strict;
use utf8;
use open ":utf8";

require $set::lib_list;

sub showOtherList {
  my ($categories, $categoryName) = @_;
  ### クエリ ###########################################################################################
  my @queryKeys = qw/mode tag category sub name author/;
  setFields({
    id       => 0,
    date     => 3,
    name     => 4,
    author   => 5,
    category => 6,
    sub      => 7,
    tags     => 8,
    hide     => 9,
    summary  => 10,
  });

  ### テンプレート読み込み #############################################################################
  my $INDEX = setupListTemplate(type => 'd', typeName => 'その他データ');
  my (undef, $qLinks) = listQueryInfo(
    queryKeys => \@queryKeys,
    indexQueryKeys => [@queryKeys, qw/page sort/],
    groupList => [],
    paginateIndex => 1,
  );
  $INDEX->param(Categories => [makeSelectOptions(
    values => $categories,
    selected => $::in{category},
    nameOf => $categoryName,
  )]);

  ### ファイル読み込み #################################################################################
  my @lines = loadLines();

  ### 検索フィルタ #####################################################################################
  @lines = filterTag(@lines) if $::in{tag};
  @lines = filterExactRegex(lines => \@lines, key => 'category') if $::in{category};
  foreach my $key (qw/name author sub/){
    @lines = filterContainsRegex(lines => \@lines, key => $key, flags => 'i') if $::in{$key};
  }

  ### ソート --------------------------------------------------
  my $sort = $::in{sort} // '';
  if($sort eq 'name'){
    my @names = map { capRecordListField($_, 'name') } @lines;
    @lines = @lines[sort { $names[$a] cmp $names[$b] } 0 .. $#names];
  }
  elsif($sort eq 'author'){
    my @authors = map { capField($_, 'author') } @lines;
    @lines = @lines[sort { $authors[$a] cmp $authors[$b] } 0 .. $#authors];
  }
  elsif($sort eq 'date'){
    my @dates = map { capField($_, 'date') } @lines;
    @lines = @lines[sort { $dates[$b] <=> $dates[$a] } 0 .. $#dates];
  }

  ### ページ処理 #######################################################################################
  my ($pageLines, $count, $page, undef, undef, $shouldSkip) = prepareGroupedPage(
    lines => \@lines, selectedGroup => 'all', hasTagQuery => $::in{tag},
  );
  my @entries;
  foreach my $line (@$pageLines){
    next if $shouldSkip->(group => 'all');
    my $pc = splitField($line);
    # 各レコード名を含む名称欄から、一覧に表示する名前を取り出す。
    my ($name) = parseRecordListDisplay($pc->{name});
    my ($subcategory) = parseRecordListDisplay($pc->{sub});
    push @entries, {
      ID => $pc->{id},
      NAME => renderCharacterName($name),
      AUTHOR => $pc->{author},
      CATEGORY => $categoryName->($pc->{category}),
      SUB => $subcategory,
      SUMMARY => trim($pc->{summary} // ''),
      TAGS => renderTagLinks($pc->{tags}),
      DATE => renderUpdateTime($pc->{date}),
      HIDE => $pc->{hide},
    };
  }

  ### テンプレートへ入力 ###############################################################################
  $INDEX->param(Lists => [makeGroupedLists(
    groupOrder => ['all'],
    groupedLists => { all => \@entries },
    count => $count,
    makePager => sub {
      my (%args) = @_;
      return makePager(count => $args{count}, page => $page, enabled => 1, queryBase => "type=d$qLinks");
    },
    makeGroup => sub {
      my (%args) = @_;
      return { Lines => $args{lines}, PAGER => $args{pager} };
    },
  )]);

  ## 検索サマリー --------------------------------------------------
  setSearchSummary(
    { nameHeader => '名称' },
    [$categoryName->($::in{category}), '大分類「%s」'],
    [$::in{sub}, '小分類「%s」'],
  );

  ### 出力 #############################################################################################
  printFinalizedList();
}

1;
