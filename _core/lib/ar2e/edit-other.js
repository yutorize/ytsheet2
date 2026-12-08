"use strict";

const gameSystem = 'ar2e';
const itemOptions = document.getElementById('item-options');
const miscOptions = document.getElementById('misc-options');

function otherClassificationControls() {
  return [form.category, form.subcategory];
}

function updateOtherClassification() {
  const category = form.category.value;
  itemOptions.hidden = itemOptions.disabled = category !== 'item';
  miscOptions.hidden = miscOptions.disabled = category !== 'misc';
}

function otherPreset(category = form.category.value, subcategory = form.subcategory.value) {
  const { itemPresets, presets } = otherSchema;
  if(category === 'item'){
    return Object.hasOwn(itemPresets, subcategory) ? itemPresets[subcategory] : itemPresets['その他'];
  }
  return Object.hasOwn(presets, category) ? presets[category] : emptyPreset;
}

function otherValueListId(label, labelSet) {
  const itemKind = labelSet || (form.category.value === 'item' ? form.subcategory.value : '');
  const { valueLists, weaponValueLists } = otherSchema;
  if(itemKind === '武器' && Object.hasOwn(weaponValueLists, label)){ return weaponValueLists[label]; }
  if(itemKind === '防具' && label === '装備部位'){ return 'list-armour-usage'; }
  return Object.hasOwn(valueLists, label) ? valueLists[label] : undefined;
}
