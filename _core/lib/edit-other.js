"use strict";

const pageSummary = document.getElementById('page-summary');
const otherForms = document.getElementById('data-forms');
const otherFieldTemplate = document.getElementById('data-field-template');
const otherSchema = JSON.parse(document.getElementById('data-presets').textContent);
const otherRecordFields = new WeakMap();
const emptyPreset = [];
const defaultsForOtherPreset = typeof otherDefaultValues === 'function' ? otherDefaultValues : () => ({});
let otherRecords;

// 初期表示 ----------------------------------------
window.addEventListener('load', () => {
  otherRecords = new RecordListEditor(document.getElementById('data-records'), {
    setupRecord: setupOtherRecord,
    onChange: count => {
      const single = count <= 1;
      document.getElementById('page-title').hidden = form.pageTitle.disabled = single;
      pageSummary.hidden = form.pageSummary.disabled = single;
      setOtherName();
    },
  });
  setupOtherClassification();
  changeColor();
  deleteLoadingArea();
});

// 送信前チェック ----------------------------------------
function formCheck() {
  if(!form.category.value){
    alert('大分類を選択してください。');
    form.category.focus();
    return false;
  }
  const names = Array.from(otherForms.children, record => form.elements[record.dataset.recordName]);
  const emptyName = names.find(input => input.value.trim() === '');
  if(emptyName){
    alert('名称を入力してください。');
    emptyName.focus();
    return false;
  }
  return otherRecords.validateLinkIds() && formPasswordCheck();
}

// 名前 ----------------------------------------
function setOtherName() {
  const pageTitle = form.pageTitle;
  const useTitle = !pageTitle.disabled && pageTitle.value.trim() !== '';
  setName(useTitle ? pageTitle.name : otherForms.firstElementChild.dataset.recordName);
}

// 分類 ----------------------------------------
function setupOtherClassification() {
  // 自動ラベルが変わる操作では、どのレコードも更新する前に一度だけ確認する。
  for(const control of otherClassificationControls()){
    const key = control.type === 'checkbox' ? 'checked' : 'value';
    let previousValue = control[key];
    let committedValue = previousValue;
    control.addEventListener('input', event => {
      const preset = otherPreset();
      const losesValues = Array.from(otherForms.children).some(record => otherRecordFields.get(record).willDiscardValues(preset));
      if(losesValues && !confirm('分類を変更すると、一部の入力済みの値が消えます。\n変更しますか？')){
        control[key] = previousValue;
        if(control.matches('.select-input > select')){ selectInputCheck(control); }
        event.stopPropagation();
        return;
      }
      previousValue = control[key];
    });
    control.addEventListener('change', event => {
      // 確認で値を戻した後もchangeが発生するため、確定値が同じならフォームに通知しない。
      const value = control[key];
      if(value === committedValue){ event.stopPropagation(); }
      committedValue = value;
    });
  }
  function updateClassification() {
    updateOtherClassification();
    for(const record of otherForms.children){ otherRecordFields.get(record).updateFields(); }
  }
  document.getElementById('data-classification').addEventListener('input', updateClassification);
  updateClassification();
}

// レコードごとの可変項目 ----------------------------------------
function createOtherField(label = '', value = '', source = '') {
  const row = otherFieldTemplate.content.firstElementChild.cloneNode(true);
  row.querySelector('[data-field-label]').value = label;
  row.querySelector('[data-field-value]').value = value;
  const sourceInput = row.querySelector('[data-field-source]');
  if(sourceInput){ sourceInput.value = source; }
  return row;
}

function setupOtherRecord(record) {
  const prefix = record.dataset.recordName.replace(/dataName$/, '');
  const list = record.querySelector('[data-fields]');
  const count = record.querySelector('[data-field-count]');
  const custom = record.querySelector('[data-custom-fields]');
  const add = record.querySelector('[data-add-field]');
  const noteLabel = record.querySelector('.data-note label');
  const selectedLabelSet = record.querySelector('[data-selected-label-set]');
  const labelSetButton = record.querySelector('[data-label-set]');
  const labelSetMenu = record.querySelector('.data-label-set-menu');
  labelSetMenu.id = record.id + '-label-set';
  labelSetButton.setAttribute('popovertarget', labelSetMenu.id);
  const previousValues = new Map();
  let activePreset;

  // 自動入力かどうかを記録していない保存済みデータでは、元のセットの初期値を基準にする。
  const savedLabelSet = selectedLabelSet.value;
  const savedCategory = Object.hasOwn(otherSchema.itemPresets, savedLabelSet) ? 'item' : savedLabelSet;
  const savedDefaults = custom.checked && savedLabelSet
    ? defaultsForOtherPreset(savedCategory, savedLabelSet) : defaultsForOtherPreset();
  for(const row of list.children){
    const source = row.querySelector('[data-field-source]');
    if(source?.value !== 'saved'){ continue; }
    const label = row.querySelector('[data-field-label]').value;
    const value = row.querySelector('[data-field-value]').value;
    source.value = Object.hasOwn(savedDefaults, label)
      ? (value === savedDefaults[label] ? 'auto' : 'manual') : '';
  }

  function updateValueHints() {
    const fields = Array.from(list.children, row => ({
      label: row.querySelector('[data-field-label]').value,
      input: row.querySelector('[data-field-value]'),
    }));
    const typeField = fields.find(({ label, input }) => label.trim() === '種別' && input.value.trim() !== '');
    const recordType = typeField?.input.value.trim();
    for(const { label, input } of fields){
      input.setAttribute('aria-label', `${label || '項目'}の値`);
      const listId = otherValueListId(label, selectedLabelSet.value, recordType);
      if(listId){ input.setAttribute('list', listId); }
      else { input.removeAttribute('list'); }
    }
  }

  function syncFields() {
    // サーバーが読み込む項目番号を、並べ替えや削除の後も画面の順番に揃える。
    Array.from(list.children).forEach((row, index) => {
      const field = `${prefix}data${index + 1}`;
      const label = row.querySelector('[data-field-label]');
      label.name = field + 'Label';
      label.readOnly = !custom.checked;
      if(label.readOnly){ label.tabIndex = -1; }
      else { label.removeAttribute('tabindex'); }
      row.querySelector('[data-field-value]').name = field + 'Value';
      const source = row.querySelector('[data-field-source]');
      if(source){ source.name = field + 'Source'; }
      row.querySelector('.handle').hidden = !custom.checked;
      row.querySelector('[data-remove-field]').hidden = !custom.checked;
    });
    updateValueHints();
    count.value = list.children.length;
  }

  function fieldsChanged() {
    syncFields();
    // 共通のフォーム変更処理へ、項目の追加・削除・並べ替えを通知する。
    count.dispatchEvent(new Event('change', { bubbles: true }));
  }

  function discardsValues(labels) {
    const remainingLabels = new Set(labels);
    // 同名の行があれば、セットに引き継がれるのは先頭の行だけ。
    return Array.from(list.children).some(row => {
      const label = row.querySelector('[data-field-label]').value;
      const value = row.querySelector('[data-field-value]').value;
      const source = row.querySelector('[data-field-source]')?.value;
      return !remainingLabels.delete(label) && value !== '' && source !== 'auto';
    });
  }

  function setFieldLabels(labels, category, subcategory) {
    const defaults = defaultsForOtherPreset(category, subcategory);
    // ラベルが一致する値を引き継ぎ、別のセットに切り替えても編集中は復元できるようにする。
    for(const row of Array.from(list.children).reverse()){
      const label = row.querySelector('[data-field-label]').value;
      const value = row.querySelector('[data-field-value]').value;
      const source = row.querySelector('[data-field-source]')?.value;
      // 手入力で空欄にした値を引き継ぎ、セットを切り替えるときだけ旧セットの自動入力値を外す。
      const hasInput = value !== '' || source === 'manual';
      const replaceDefault = activePreset !== undefined && source === 'auto';
      if(hasInput && !replaceDefault){ previousValues.set(label, { value, source }); }
      else { previousValues.delete(label); }
    }
    list.replaceChildren(...labels.map(label => {
      const previous = previousValues.get(label);
      if(previous){ return createOtherField(label, previous.value, previous.source); }
      if(Object.hasOwn(defaults, label)){ return createOtherField(label, defaults[label], 'auto'); }
      return createOtherField(label);
    }));
  }

  const sortable = Sortable.create(list, {
    animation: 150,
    handle: '.handle',
    onUpdate: fieldsChanged,
  });
  function updateFields() {
    noteLabel.textContent = otherSchema.noteHeadings[form.category.value] ?? otherSchema.noteHeadings[''];
    const preset = custom.checked ? null : otherPreset();
    if(preset && preset !== activePreset){
      setFieldLabels(preset);
    }
    activePreset = preset;
    add.hidden = !custom.checked;
    labelSetButton.hidden = !custom.checked;
    if(!custom.checked){
      selectedLabelSet.value = '';
      labelSetMenu.hidePopover?.();
    }
    sortable.option('disabled', !custom.checked);
    syncFields();
  }
  otherRecordFields.set(record, {
    updateFields,
    willDiscardValues: preset => !custom.checked && preset !== activePreset && discardsValues(preset),
  });
  updateFields();

  custom.addEventListener('change', event => {
    if(!custom.checked && discardsValues(otherPreset())
      && !confirm('自由記入を解除すると、一部の入力済みの値が消えます。\n解除しますか？')){
      custom.checked = true;
      event.stopPropagation();
      return;
    }
    updateFields();
  });
  labelSetMenu.addEventListener('click', event => {
    const option = event.target.closest('button[data-category]');
    if(!custom.checked || !option){ return; }
    const { category, subcategory } = option.dataset;
    const labels = otherPreset(category, subcategory);
    if(discardsValues(labels) && !confirm('ラベルセットを適用すると、一部の入力済みの値が消えます。\n適用しますか？')){ return; }
    selectedLabelSet.value = subcategory || category;
    setFieldLabels(labels, category, subcategory);
    labelSetMenu.hidePopover();
    fieldsChanged();
  });
  add.addEventListener('click', () => {
    const row = createOtherField();
    list.append(row);
    fieldsChanged();
    row.querySelector('[data-field-label]').focus();
  });
  list.addEventListener('input', event => {
    if(!event.target.matches('[data-field-label], [data-field-value]')){ return; }
    const row = event.target.closest('.data-field');
    const source = row.querySelector('[data-field-source]');
    if(source){ source.value = 'manual'; }
    if(event.target.matches('[data-field-label]') || row.querySelector('[data-field-label]').value.trim() === '種別'){
      updateValueHints();
    }
  });
  list.addEventListener('click', event => {
    if(!event.target.matches('[data-remove-field]')){ return; }
    const row = event.target.closest('.data-field');
    if(Array.from(row.querySelectorAll('input:not([type=hidden])')).some(input => input.value !== '') && !confirm(delConfirmText)){ return; }
    const nextRow = row.nextElementSibling ?? row.previousElementSibling;
    row.remove();
    fieldsChanged();
    (nextRow?.querySelector('[data-remove-field]') ?? add).focus();
  });
}
