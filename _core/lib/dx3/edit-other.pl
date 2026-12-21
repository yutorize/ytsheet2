############# フォーム・その他データ #############
use strict;
use utf8;
use open ":utf8";
use JSON::PP ();

### ライブラリ読み込み ###############################################################################
require $set::data_syndrome;
require $::core_dir . '/lib/dx3/edit-datalist.pl';
require $::core_dir . '/lib/dx3/data-other.pl';

### データ読み込み ###################################################################################
my $records = data::dx3_other::recordList();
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

my @categoryOptions = map { $_ . '=>' . data::dx3_other::categoryName($_) } data::dx3_other::categories();
my $itemHidden = ($pc{category} // '') eq 'item' ? '' : 'hidden disabled';
my $itemNoteHidden = ($itemHidden || !($pc{uniqueItem} || $pc{specialItem})) ? 'hidden disabled' : '';
my $effectHidden = ($pc{category} // '') eq 'effect' ? '' : 'hidden disabled';
my $dloisHidden = ($pc{category} // '') eq 'dlois' ? '' : 'hidden disabled';
my $miscHidden = ($pc{category} // '') eq 'misc' ? '' : 'hidden disabled';
my @labelSets = (
  (map { [item => $_, $_] } data::dx3_other::itemSubcategories()),
  (map { [$_, '', data::dx3_other::categoryName($_)] }
    grep { $_ ne 'item' && @{ data::dx3_other::preset({ category => $_ }) } } data::dx3_other::categories()),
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
          @{[ selectInput 'subcategory', '', data::dx3_other::itemSubcategories() ]}
          <div class="item-flags">
            @{[ checkbox 'uniqueItem', 'ユニークアイテム' ]}
            @{[ checkbox 'specialItem', 'スペシャルアイテム' ]}
          </div>
          @{[ input 'itemClassificationNote', 'text', '', qq|$itemNoteHidden list="list-item-classification-note" aria-label="小分類の補足" placeholder="小分類の補足"| ]}
        </dl>
      </fieldset>
      <fieldset id="effect-options" $effectHidden>
        <dl><dt>シンドローム<dd>
          @{[ selectInput 'syndrome', '', @data::syndromes, '一般', 'レネゲイドビーイング' ]}
          <div>
            @{[ checkbox 'easyEffect', 'イージーエフェクト' ]}
            @{[ checkbox 'enemyEffect', 'エネミーエフェクト' ]}
          </div>
        </dl>
      </fieldset>
      <fieldset id="dlois-options" $dloisHidden>
        <dl><dt>小分類<dd>@{[ input 'dloisSubcategory', 'text', '', 'list="list-dlois-subcategory" aria-label="小分類"' ]}</dl>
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
my $schema = JSON::PP->new->canonical->encode(data::dx3_other::editorSchema());
$schema =~ s/</\\u003c/g;
my $labelOptions = join '', map { '<option value="'.escapePcData($_).'">' } data::dx3_other::fieldLabels();
print renderEditPageEnd(
  notes => '©FarEast Amusement Research Co.,Ltd.「ダブルクロスThe 3rd Edition」',
  extraHtml => qq|<script type="application/json" id="data-presets">$schema</script>|
    . qq|<datalist id="list-data-label">$labelOptions</datalist>|
    . data::dx3_datalist::render('list-item-classification-note', 'list-dlois-subcategory', data::dx3_other::valueListIds())
    . '<template id="data-field-template">'.renderOtherFieldRow().'</template>',
);

### レコードごとの入力欄 --------------------------------------------------
sub renderOtherFields {
  my ($prefix) = @_;
  my @rows = data::dx3_other::rows(\%pc, $prefix);
  my $noteHeading = data::dx3_other::noteHeading($pc{category});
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
  return <<~"HTML";
    <dl class="data-field">
      <dt>
        <span class="handle" aria-hidden="true" title="ドラッグして並べ替え" hidden></span>
        <input type="text"$label list="list-data-label" aria-label="項目ラベル" data-field-label readonly tabindex="-1">
      <dd>
        <input type="text"$value aria-label="項目の値" data-field-value>
        <button type="button" data-remove-field hidden>削除</button>
    </dl>
  HTML
}

1;
