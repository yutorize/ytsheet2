"use strict";

const gameSystem = 'dx3';
const itemOptions = document.getElementById('item-options');
const effectOptions = document.getElementById('effect-options');
const dloisOptions = document.getElementById('dlois-options');
const miscOptions = document.getElementById('misc-options');
const subcategorySelect = itemOptions.querySelector('select');

function otherClassificationControls() {
  return [form.category, subcategorySelect, subcategorySelect.nextElementSibling, form.uniqueItem];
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
