############# フォーム・その他データ #############
use strict;
use utf8;
use open ":utf8";
use JSON::PP ();

### ライブラリ読み込み ###############################################################################
require $::core_dir . '/lib/ar2e/edit-datalist.pl';
require $::core_dir . '/lib/ar2e/data-other.pl';

### データ読み込み ###################################################################################
my $records = data::ar2e_other::recordList();
# 過去ログを編集するときも、リンクIDの採番には最新シートの情報を使う。
my ($data, undef, $message, $latest) = loadSheetData(
  $::mode eq 'edit' ? $records->lastNumberKey() : (),
);
our %pc = %$data;
our $isNewSheet = isNewSheet();

### 初期設定 --------------------------------------------------
if($isNewSheet){
  $pc{author} = (getPlayerName($::LOGIN_ID))[0];
  $pc{protect} ||= $::LOGIN_ID ? 'account' : 'password';
}
%pc = applyCustomizedInitialValues(\%pc, 'd') if $::mode eq 'blanksheet';
if(my $formError = $records->normalizeForm(\%pc, allowInvalidIds => 1)){ error($formError); }

my $sheetName = $records->sheetName(\%pc);
my @order = $records->prepareForm(\%pc, $latest);
my $single = @order <= 1;

### 改行処理 --------------------------------------------------
# 入力途中のバックアップには入力時の改行が残っている。
my @multilineKeys = ('pageSummary', map { "${_}note" } $records->prefixes(\%pc));
convertEscapedBrToNewlines(\%pc, @multilineKeys) unless $::in{backupJSON};
$pc{$_} = escapeThanSign($pc{$_}) foreach grep { defined $pc{$_} } @multilineKeys;
setDefaultColors(\%pc);
$message = applyMessageName($message, $sheetName);

### フォーム表示 #####################################################################################
print renderEditPageStart(
  title => (removeTags removeRuby unescapeTags $sheetName),
  extraJsTop => qq|<script src="$::core_dir/lib/edit-record-list.js?$::ver" defer></script>|,
  extraJsMid => qq|<script src="$::core_dir/lib/edit-other.js?$::ver" defer></script>|,
);
print renderEditHeaderMenu(
  tabsHtml => <<~'HTML',
    <li onclick="sectionSelect('common');" class="sheet-main"><span>その他データ</span>
  HTML
);
print qq|<aside class="message">$message</aside>| if $message;

my @categoryOptions = map { $_ . '=>' . data::ar2e_other::categoryName($_) } data::ar2e_other::categories();
my $category = $pc{category} // '';
my $itemHidden = $category eq 'item' ? '' : 'hidden disabled';
my $skillHidden = $category eq 'skill' ? '' : 'hidden disabled';
my $miscHidden = $category eq 'misc' ? '' : 'hidden disabled';
$pc{subcategory} = data::ar2e_other::itemSubcategory($pc{subcategory});
my @labelSets = (
  (map { [item => $_, "アイテム／$_"] } data::ar2e_other::itemSubcategories()),
  (map { [$_, '', data::ar2e_other::categoryName($_)] }
    grep { $_ ne 'item' && @{ data::ar2e_other::preset({ category => $_ }) } } data::ar2e_other::categories()),
);
my $labelSetOptions = join '', map {
  my ($category, $subcategory, $name) = @$_;
  qq|<button type="button" class="item" data-category="$category" data-subcategory="$subcategory">$name</button>|
} @labelSets;
print <<"HTML";
  <section id="section-common">
    @{[ renderProtectBlock() ]}
    @{[ renderVisibilityBlock() ]}
    <div class="box" id="group">
      <dl><dt>タグ<dd>@{[ input 'tags' ]}</dl>
    </div>
    <div class="box in-toc" id="name-form" data-content-title="ページ情報">
      <div id="page-title" @{[ $single ? 'hidden' : '' ]}>
        <dl><dt>ページタイトル<dd>@{[ input 'pageTitle', 'text', 'setOtherName', ($single ? 'disabled' : '') ]}</dl>
      </div>
      <dl id="player-name"><dt>データ製作者<dd>@{[ input 'author' ]}</dl>
    </div>
    <div class="box in-toc" id="data-classification" data-content-title="分類">
      <dl><dt>大分類
        <dd><select name="category" required>@{[ option 'category', @categoryOptions ]}</select>
      </dl>
      <fieldset id="item-options" $itemHidden>
        <dl><dt>小分類<dd>
          <select name="subcategory">@{[ option 'subcategory', map { $_ eq 'その他' ? "DEF=$_" : $_ } data::ar2e_other::itemSubcategories() ]}</select>
        </dl>
      </fieldset>
      <fieldset id="skill-options" $skillHidden>
        <dl><dt>小分類<dd>@{[ input 'skillSubcategory', 'text', '', 'aria-label="小分類"' ]}</dl>
      </fieldset>
      <fieldset id="misc-options" $miscHidden>
        <dl><dt>小分類<dd>@{[ input 'miscSubcategory', 'text', '', 'aria-label="小分類"' ]}</dl>
      </fieldset>
    </div>
    <div class="box autosize" id="page-summary" @{[ $single ? 'hidden' : '' ]}>
      <h2><label for="page-summary-text">概要</label></h2>
      @{[ textarea 'pageSummary', '', 'id="page-summary-text"' . ($single ? ' disabled' : '') ]}
    </div>
    @{[ renderRecordList($records, \@order, \&renderOtherFields, 'data') ]}
  </section>
HTML

### 可変項目の定義とひな形 --------------------------------------------------
my $schema = JSON::PP->new->canonical->encode(data::ar2e_other::editorSchema());
$schema =~ s/</\\u003c/g;
my $labelOptions = join '', map { '<option value="'.escapePcData($_).'">' } data::ar2e_other::fieldLabels();
print renderEditPageEnd(
  notes => '©FarEast Amusement Research Co.,Ltd.「アリアンロッドRPG 2E」',
  extraHtml => qq|<script type="application/json" id="data-presets">$schema</script>|
    . qq|<datalist id="list-data-label">$labelOptions</datalist>|
    . data::ar2e_datalist::render(data::ar2e_other::valueListIds())
    . '<template id="data-field-template">'.renderOtherFieldRow().'</template>',
);

### レコードごとの入力欄 --------------------------------------------------
sub renderOtherFields {
  my ($prefix) = @_;
  my @rows = data::ar2e_other::rows(\%pc, $prefix);
  my $noteHeading = data::ar2e_other::noteHeading($pc{category});
  my $noteId = "${prefix}note";
  local $pc{"${prefix}dataNum"} = scalar @rows;
  return <<~"HTML";
    <dl class="record-name">
      <dt>名称<dd>@{[ input "${prefix}dataName", 'text', 'setOtherName', 'aria-label="名称" required' ]}
    </dl>
    <dl><dt>項目ラベル
      <dd>
        @{[ checkbox "${prefix}dataCustom", '自由記入', '', 'data-custom-fields' ]}
        <button type="button" data-label-set
          aria-label="ラベルセットを選択" title="ラベルセットを選択" hidden>ラベルセット▼</button>
        <div class="data-label-set-menu" popover>$labelSetOptions</div>
    </dl>
    @{[ input "${prefix}dataNum", 'hidden', '', 'data-field-count' ]}
    @{[ input "${prefix}dataLabelSet", 'hidden', '', 'data-selected-label-set' ]}
    <div class="data-field-list" data-fields>
      @{[ map { renderOtherFieldRow("${prefix}data".($_ + 1), $rows[$_]) } 0 .. $#rows ]}
    </div>
    <button type="button" data-add-field hidden>項目を追加</button>
    <dl class="data-note autosize">
      <dt><label for="$noteId">$noteHeading</label>
      <dd>@{[ textarea $noteId, '', qq|id="$noteId"| ]}
    </dl>
  HTML
}

# 保存済みの行と、JavaScriptで追加する空の行に同じHTMLを使う。
sub renderOtherFieldRow {
  my ($field, $row) = @_;
  my $label = $row ? qq| name="${field}Label" value="$row->{LABEL}"| : '';
  my $value = $row ? qq| name="${field}Value" value="$row->{VALUE}"| : '';
  my $source = $row ? qq| name="${field}Source" value="$row->{SOURCE}"| : '';
  return <<~"HTML";
    <dl class="data-field">
      <dt>
        <span class="handle" aria-hidden="true" title="ドラッグして並べ替え" hidden></span>
        <input type="text"$label list="list-data-label" aria-label="項目ラベル" data-field-label readonly tabindex="-1">
      <dd>
        <input type="text"$value aria-label="項目の値" data-field-value>
        <input type="hidden"$source data-field-source>
        <button type="button" data-remove-field hidden>削除</button>
    </dl>
  HTML
}

1;
