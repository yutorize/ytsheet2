"use strict";

const gameSystem = 'dx3';
const classification = document.getElementById('data-classification');
const itemOptions = document.getElementById('item-options');
const effectOptions = document.getElementById('effect-options');
const dloisOptions = document.getElementById('dlois-options');
const miscOptions = document.getElementById('misc-options');
const subcategorySelect = itemOptions.querySelector('select');
const otherForms = document.getElementById('data-forms');
const otherFieldTemplate = document.getElementById('data-field-template');
const otherSchema = JSON.parse(document.getElementById('data-presets').textContent);
const otherRecordFields = new WeakMap();
const emptyPreset = [];
let otherRecords;

// 初期表示 ----------------------------------------
window.addEventListener('load', () => {
  restoreFreeSelection(subcategorySelect);
  restoreFreeSelection(effectOptions.querySelector('select'));
  otherRecords = new RecordListEditor(document.getElementById('data-records'), {
    setupRecord: setupOtherRecord,
    onChange: count => {
      document.getElementById('page-title').hidden = count <= 1;
      form.pageTitle.disabled = count <= 1;
      setOtherName();
    },
  });
  setupOtherClassification();
  changeColor();
  deleteLoadingArea();
});

// 選択肢にない保存値を、selectInputの自由入力欄に戻す。
function restoreFreeSelection(select) {
  if(select.selectedOptions[0]?.dataset.free !== 'fixed'){ return; }
  select.nextElementSibling.value = select.value;
  select.querySelector('option[data-free="input"]').selected = true;
  selectInputCheck(select);
}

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
  for(const control of [form.category, subcategorySelect, subcategorySelect.nextElementSibling, form.uniqueItem]){
    const key = control.type === 'checkbox' ? 'checked' : 'value';
    let previousValue = control[key];
    let committedValue = previousValue;
    control.addEventListener('input', event => {
      const preset = otherPreset();
      const losesValues = Array.from(otherForms.children).some(record => otherRecordFields.get(record).willDiscardValues(preset));
      if(losesValues && !confirm('分類を変更すると、一部の入力済みの値が消えます。\n変更しますか？')){
        control[key] = previousValue;
        if(control === subcategorySelect){ selectInputCheck(control); }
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
  classification.addEventListener('input', updateOtherClassification);
  updateOtherClassification();
}

function updateOtherClassification() {
  const category = form.category.value;
  // 非表示の分類の入力欄は送信対象からも外す。
  itemOptions.hidden = itemOptions.disabled = category !== 'item';
  const itemNote = form.itemClassificationNote;
  itemNote.hidden = itemNote.disabled = itemOptions.disabled || !(form.uniqueItem.checked || form.specialItem.checked);
  effectOptions.hidden = effectOptions.disabled = category !== 'effect';
  dloisOptions.hidden = dloisOptions.disabled = category !== 'dlois';
  miscOptions.hidden = miscOptions.disabled = category !== 'misc';
  for(const record of otherForms.children){ otherRecordFields.get(record).updateFields(); }
}

function otherSubcategory() {
  return subcategorySelect.selectedOptions[0]?.dataset.free === 'input'
    ? subcategorySelect.nextElementSibling.value : subcategorySelect.value;
}

function otherPreset(category = form.category.value, subcategory = otherSubcategory()) {
  if(category !== 'item'){ return otherSchema.presets[category] ?? emptyPreset; }

  const presets = otherSchema.itemPresets;
  const choices = Object.hasOwn(presets, subcategory) ? presets[subcategory] : presets[''];
  const kind = form.category.value === 'item' && form.uniqueItem.checked ? 'experience' : 'standard';
  return choices[kind] ?? choices.standard;
}

// ラベルセットが選ばれていれば、シートの分類より優先して値の候補を決める。
function otherValueListId(label, labelSet) {
  const isItem = labelSet
    ? Object.hasOwn(otherSchema.itemPresets, labelSet)
    : !itemOptions.disabled;
  if(isItem && Object.hasOwn(otherSchema.itemValueLists, label)){
    const choices = otherSchema.itemValueLists[label];
    const subcategory = labelSet || otherSubcategory();
    return Object.hasOwn(choices, subcategory) ? choices[subcategory] : choices[''];
  }
  return Object.hasOwn(otherSchema.valueLists, label) ? otherSchema.valueLists[label] : undefined;
}

// レコードごとの可変項目 ----------------------------------------
function createOtherField(label = '', value = '') {
  const row = otherFieldTemplate.content.firstElementChild.cloneNode(true);
  row.querySelector('[data-field-label]').value = label;
  row.querySelector('[data-field-value]').value = value;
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

  function updateValueHints(row) {
    const label = row.querySelector('[data-field-label]').value;
    const value = row.querySelector('[data-field-value]');
    value.setAttribute('aria-label', `${label || '項目'}の値`);
    const listId = otherValueListId(label, selectedLabelSet.value);
    if(listId){ value.setAttribute('list', listId); }
    else { value.removeAttribute('list'); }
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
      row.querySelector('.handle').hidden = !custom.checked;
      row.querySelector('[data-remove-field]').hidden = !custom.checked;
      updateValueHints(row);
    });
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
      return !remainingLabels.delete(label) && value !== '';
    });
  }

  function setFieldLabels(labels) {
    // ラベルが一致する値を引き継ぎ、別のセットに切り替えても編集中は復元できるようにする。
    for(const row of Array.from(list.children).reverse()){
      previousValues.set(row.querySelector('[data-field-label]').value, row.querySelector('[data-field-value]').value);
    }
    list.replaceChildren(...labels.map(label => createOtherField(label, previousValues.get(label))));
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
    setFieldLabels(labels);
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
    if(event.target.matches('[data-field-label]')){ updateValueHints(event.target.closest('.data-field')); }
  });
  list.addEventListener('click', event => {
    if(!event.target.matches('[data-remove-field]')){ return; }
    const row = event.target.closest('.data-field');
    if(Array.from(row.querySelectorAll('input')).some(input => input.value !== '') && !confirm(delConfirmText)){ return; }
    const nextRow = row.nextElementSibling ?? row.previousElementSibling;
    row.remove();
    fieldsChanged();
    (nextRow?.querySelector('[data-remove-field]') ?? add).focus();
  });
}
