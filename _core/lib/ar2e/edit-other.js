"use strict";

const gameSystem = 'ar2e';
const itemOptions = document.getElementById('item-options');
const skillOptions = document.getElementById('skill-options');
const miscOptions = document.getElementById('misc-options');

function otherClassificationControls() {
  return [form.category, form.subcategory];
}

function updateOtherClassification() {
  const category = form.category.value;
  itemOptions.hidden = itemOptions.disabled = category !== 'item';
  skillOptions.hidden = skillOptions.disabled = category !== 'skill';
  miscOptions.hidden = miscOptions.disabled = category !== 'misc';
}

function otherPreset(category = form.category.value, subcategory = form.subcategory.value) {
  const { itemPresets, presets } = otherSchema;
  if(category === 'item'){
    return Object.hasOwn(itemPresets, subcategory) ? itemPresets[subcategory] : itemPresets['その他'];
  }
  return Object.hasOwn(presets, category) ? presets[category] : emptyPreset;
}

function otherValueListId(label, labelSet, recordType) {
  if(label === '対象' && recordType === 'トラップ'){ return otherSchema.trapTargetValueList; }
  const itemKind = labelSet || (form.category.value === 'item' ? form.subcategory.value : '');
  const { valueLists, itemValueLists } = otherSchema;
  if(Object.hasOwn(itemValueLists, itemKind) && Object.hasOwn(itemValueLists[itemKind], label)){
    return itemValueLists[itemKind][label];
  }
  return Object.hasOwn(valueLists, label) ? valueLists[label] : undefined;
}

function otherDefaultValues(category = form.category.value, subcategory = form.subcategory.value) {
  const { itemDefaults, categoryDefaults } = otherSchema;
  if(category === 'item'){
    return Object.hasOwn(itemDefaults, subcategory) ? itemDefaults[subcategory] : {};
  }
  return Object.hasOwn(categoryDefaults, category) ? categoryDefaults[category] : {};
}
