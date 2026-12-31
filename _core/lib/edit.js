"use strict";
const form = document.sheet;
let sheetType;
window.addEventListener('load', function(e) {
  sheetType = gameSystem + (form.type ? form.type.value : '');
});

const delConfirmText = '項目に値が入っています。本当に削除しますか？';

const saveState = document.getElementById('save-state');
const saveButton = document.querySelector('#header-menu .submit');
// 内容変更チェック ----------------------------------------
let formChangeCount = 0;
form.addEventListener('change', () => {
  formChangeCount++;
  saveInfo('unsaved');
});
window.addEventListener('beforeunload', function(e) {
  if(formChangeCount || saving) {
    e.preventDefault();
    e.returnValue = '他のページに移動しますか？';
    if(form.mode.value == 'make'){ backupFormInputs(); }
  }
});

// 送信 ----------------------------------------
let saving = 0;
let lockedImageControls = [];
function formSubmit() {
  if(saving || form.inert){ return; }
  if(!formCheck()){ return false; }
  if(Object.keys(pendingImages).length){
    alert('画像の読み込み・変換が終わってから保存してください。');
    return false;
  }

  if(typeof imageType !== "undefined" && imageType === 'character'){
    // ドラッグ中のCtrl+Sでも、位置変更の通知を送信前に済ませる。
    imageDragEnd();
    saveCurrentImageLayout();
  }

  const formData = new FormData(form);
  const submittedPassword = formData.get('pass') || '';
  for(const [imageNo, compressedImageFile] of Object.entries(compressedImageFiles)){
    const suffix = imageNo == '1' ? '' : imageNo;
    formData.set(`imageFile${suffix}`, compressedImageFile, compressedImageFile.name);
  }

  for (const key of formData.keys()) {
    if(/\[\]$/.test(key)){
      formData.set(key.replace(/\[\]$/,''), formData.getAll(key));
      formData.delete(key);
    }
  }
  if(base64Mode){
    for(let item of formData){
      if(item[0] === 'mode'){ continue; }
      if(typeof item[1] === 'string' || typeof item[1] === 'number'){
        formData.set(item[0], btoa(unescape(encodeURIComponent(item[1]))) );
      }
    }
    formData.set('base64mode', 1);
  }
  const options = {
    method: 'POST',
    body: formData,
  }
  saveInfo('saving','保存中...');
  const sendCount = formChangeCount;
  formChangeCount = 0;
  const action = form.getAttribute("action");
  fetch(action, options)
  .then(async response => {
    let data;
    try {
      data = await response.json();
    }
    catch(e){
      throw Error(response.statusText || '通信エラー');
    }
    if(!response.ok){
      throw Error(data.message || response.statusText);
    }
    return data;
  })
    .then(data => {
      if(data.result === 'make'){
        showCreatedSheet(data.message);
      }
      else if(data.result === 'ok'){
        console.log(data.message);
        const protectType = form.protect.value;
        form.protectOld.value = protectType;
        if(document.getElementById('edit-protect')){
          if(protectType === 'password'){
            form.pass.type = 'hidden';
          }
          else {
            form.pass.type = 'password';
            form.pass.value = '';
          }
        }
        document.querySelectorAll('form[data-sheet-auth]').forEach(actionForm => {
          actionForm.elements.pass.value = submittedPassword;
        });
        if(form.editingImageRevision && data.data?.imageRevision){
          form.editingImageRevision.value = data.data.imageRevision;
        }
        if(typeof imageType !== "undefined" && imageType === 'character'){
          if(!formChangeCount && data.data?.mainImage !== undefined){
            const mainImage = String(data.data.mainImage || '');
            form.querySelectorAll('input[name="mainImage"]').forEach(input => {
              input.checked = input.value === mainImage;
            });
            checkMainImage(mainImage);
          }
          const newImageData = data?.data?.newImageData || {};
          Object.keys(newImageData).forEach(imageNo => {
            const suffix = imageSuffix(imageNo);
            clearImageSelection(imageNo);
            if(newImageData[imageNo].ext === ''){
              if(imageURLs[imageNo]){
                URL.revokeObjectURL(imageURLs[imageNo]);
                imageURLs[imageNo] = '';
                form[`image${suffix}`].value = '';
                form[`imageUpdate${suffix}`].value = '';
              }
              document.querySelector(`#image-select-buttons img[data-num="${imageNo}"]`).src = emptyImageURL;
              if(imageNo == editingImageNo){
                document.getElementById('image').style.backgroundImage = '';
                document.querySelectorAll('.image-custom-view').forEach((obj) => {
                  obj.style.backgroundImage = '';
                });
              }
            }
            else if(newImageData[imageNo].ext){
              form[`image${suffix}`].value = newImageData[imageNo].ext;
              form[`imageUpdate${suffix}`].value = newImageData[imageNo].update;
            }
          });
        }
        else if(typeof imageType !== "undefined" && imageType === 'symbol' && data.data?.newImageData?.[1]){
          const image = data.data.newImageData[1];
          form.image.value = image.ext;
          form.imageUpdate.value = image.update;
          // 削除時はプレビューも消し、差し替え時は新しい画像を残す。
          if(image.ext === ''){ cancelImageSelection(1); }
          else { clearImageSelection(1); }
        }
        saveInfo('saved');
      }
      else{
        throw Error(data.result === 'error' ? data.message : "保存できませんでした。");
      }
    })
    .catch(error => {
      if(!formChangeCount){ formChangeCount = sendCount; }
      saveInfo('error');
      alert(error);
    })
}
function showCreatedSheet(id){
  // 作成済みのシートを再送信しないよう、下書きの削除に失敗しても遷移する。
  try { localStorage.removeItem('formData-'+sheetType); }
  catch(error){ console.warn(error); }
  saveInfo('saved');

  const url = './?id='+encodeURIComponent(id);
  // 遷移が遅れたり中断された場合は、フォームの外から作成済みシートを開けるようにする。
  setTimeout(() => {
    const dialog = document.getElementById('dialog-sheet-created');
    const link = dialog.querySelector('a');
    link.href = url;
    link.addEventListener('click', e => {
      if(e.ctrlKey || e.metaKey || e.shiftKey || e.altKey){ return; }
      e.preventDefault();
      window.location.replace(url);
    });
    dialog.addEventListener('cancel', e => e.preventDefault());
    dialog.showModal();
  }, 500);
  window.location.replace(url);
}
function formCheck(){
  if(form.characterName.value === ''){
    alert('キャラクター名を入力してください。');
    form.characterName.focus();
    return false;
  }
  if(!formPasswordCheck()){
    return false;
  }
  
  return true;
}
function formPasswordCheck(){
  if(form.protect.value === 'password' && form.pass.type !== 'hidden' && form.pass.value === ''){
    alert('パスワードが入力されていません。');
    form.pass.focus();
    return false;
  }
  return true;
}
function saveInfo(type,message){
  if     (type === 'unsaved'){
    message ||= `未保存`;
  }
  else if(type === 'saving'){
    saving = 1;
    saveButton.classList.add('dimmed');
    // 新規作成後は画面が移るため、送信後の追加入力を防ぐ。下書き用のFormDataには値を残す。
    if(form.mode.value === 'make'){ form.inert = true; }
    // 無効な入力欄は送信されないため、FormDataの作成後に操作を止める。
    lockedImageControls = form.querySelectorAll(
      'input[type="file"][name^="imageFile"]:enabled, input[name^="imageDelete"]:enabled, button[id^="cancel-image-"]:enabled'
    );
    lockedImageControls.forEach(control => { control.disabled = true; });
  }
  else if(type === 'saved' || type === 'error'){
    // 作成成功時は遷移まで再送信も防ぐ。
    if(type === 'error' && form.mode.value === 'make'){ form.inert = false; }
    if(formChangeCount){ message ||= `未保存`; type = 'unsaved'; }
    else if(type === 'saved'){ message ||= `保存完了`; }
    lockedImageControls.forEach(control => { control.disabled = false; });
    lockedImageControls = [];
    saveButton.classList.remove('dimmed');
    saving = 0;
  }
  saveState.classList.remove(...saveState.classList);
  if(type){
    saveState.classList.add(type);
    saveState.innerHTML = message || '';
  }
}
// ショートカット
document.addEventListener('keydown', e => {
  if (e.ctrlKey && (e.key === 's' || e.key === 'S')) {
    e.preventDefault();
    const nowFocus = document.activeElement;
    document.activeElement.blur();
    nowFocus.focus();
    formSubmit();
  }
});
// 新規シートの入力内容のバックアップ ----------------------------------------
function backupFormInputs() {
  const formData = new FormData(form);
  let obj = Object.fromEntries(formData.entries());
  delete obj.mode;
  delete obj._token;
  delete obj.id;
  delete obj.pass;
  delete obj.mainImage;
  for(const key of Object.keys(obj)){
    if(/^imageFile\d*$/.test(key) || /^image(?:Update)?\d*$/.test(key)){ delete obj[key]; }
  }
  const formDataJSON = JSON.stringify(obj);
  localStorage.setItem('formData-'+sheetType, formDataJSON);
  console.log('backupFormInputs(): formData-'+sheetType)
}
window.addEventListener('load', () => {
  if(form.mode.value == 'make'){
    const savedFormData = localStorage.getItem('formData-'+sheetType);
    if (savedFormData && !document.querySelector('.data-imported')) {
      if(confirm("入力途中の新規シートが残っています。復元しますか？\nキャンセルすると、入力途中のシートを破棄して新規作成を始めます。")){
        // 増減項目の対処の都合で画面遷移を挟む
        let restoreForm = document.createElement("form");
        restoreForm.style.display = 'none';
        restoreForm.setAttribute("action", './');
        restoreForm.setAttribute("method", "post");
        for(const data of [
          ['backupJSON', savedFormData],
          ['mode', 'convert'],
        ]){
          const input = document.createElement('input');
          input.setAttribute('name', data[0]);
          input.setAttribute('value', data[1]);
          restoreForm.appendChild(input);
        }
        document.body.appendChild(restoreForm);
        restoreForm.submit();
        //一旦没の処理
        //const parsedData = JSON.parse(savedFormData);
        //Object.entries(parsedData).forEach(([key, value]) => {
        //  if (form[key] && value != "") {
        //    if(form[key] === 'checkbox' && value){
        //      form[key].checked = true;
        //    }
        //    else { form[key].value = value; }
        //  }
        //});
      }
      else {
        localStorage.removeItem('formData-'+sheetType);
      }
    }
    form.addEventListener('change', backupFormInputs);
  }
});

// 名前 ----------------------------------------
function setName(main = document.getElementById('main-name')?.name){
  const sub = document.getElementById('sub-name')?.name;

  console.log(`setName():`, main, sub);
  
  let output = '';
  if(vCheck('aka')){ output += '<span class="aka">“'+(setRuby('aka'))+'”</span>' }
  if(vCheck(main)){ output += setRuby(main);}
  if(vCheck(sub)){ output += output ? `<small>（${setRuby(sub)}）</small>` : setRuby(sub);}
  output ||= '（名称未入力）';

  document.querySelector('#header-menu > h2 > span').innerHTML = output;
  document.querySelectorAll('.color-sample .name').forEach(div => {
    div.innerHTML = output;
  })

  function setRuby(name) {
    const text = escapeName(form[name].value);
    if(vCheck(name+'Ruby')){ return `<ruby>${text}<rp>(</rp><rt>${escapeName(form[name+'Ruby'].value)}</rt><rp>)</rp></ruby>` }
    else { return ruby(text) }
  }
  function escapeName(text) {
    return text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;').replaceAll("'", '&#39;');
  }
  function vCheck(id){
    if(form[id]){ return form[id].value; }
    else { return '' }
  }
}
const fontWeight = {};
function setFonts(){
  console.log(`setFonts()`);
  fontList.forEach(data => {
    fontWeight[data[0]] = data[1];
    setGoogleFont(data[0], "フォント");
  });
}
function changeNameFont(){
  if(!form.nameFont){ return; }
  console.log(`changeNameFont()`);
  const fontName = form.nameFont.value;
  const h2 = document.querySelector('h2');
  const targets = [...document.querySelectorAll('.color-sample .name')];

  if(fontName){
    setGoogleFont(fontName, h2.innerText);
    targets.forEach(target => {
      target.style.fontFamily = `"${fontName}"`
      target.style.fontWeight = fontWeight[fontName] || 'bold';
    });
  }
  else {
    targets.forEach(target => {
      target.style.fontFamily = null;
      target.style.fontWeight = null;
    });
  }
}
async function setGoogleFont(fontName, charaName){
  let urlFamilyName = fontName.replace(/ /g, "+");
  if(Number(fontWeight[fontName])){ urlFamilyName += `:wght@${fontWeight[fontName]}` }
  const googleApiUrl = `https://fonts.googleapis.com/css2?family=${urlFamilyName}&text=${encodeURIComponent(charaName)}`;

  const response = await fetch(googleApiUrl);
  if (response.ok) {
    const cssFontFace = await response.text();
    const matchUrls = cssFontFace.match(/url\(.+?\)/g);
    if (!matchUrls) throw new Error("フォントが見つかりませんでした");
    
    for (const url of matchUrls) {
      const font = new FontFace(fontName, url);
      await font.load();
      document.fonts.add(font);
    }
  }
}

// ルビ置換 ----------------------------------------
function ruby(text){
  return text.replace(/[|｜](.+?)《(.+?)》/g, "<ruby>$1<rp>(</rp><rt>$2</rt><rp>)</rp></ruby>");
}

// 最新のデータを取得 ----------------------------------------
let newestData = {};
async function getNewestData(){
  const id = form.id.value;
  
  const action = form.getAttribute("action")
  const options = {
    method: 'POST',
    body: new URLSearchParams({'id':id, 'mode':'json'}),
  }
  await fetch(action, options)
    .then(response => response.json())
    .then(data => {
      newestData = data;
    })
}
async function setNewestSingleData(name){
  await getNewestData();
  setNewestValue(name)
}
async function setNewestHistoryData(){
  await getNewestData();
  while(newestData['historyNum'] > Number(form.historyNum.value)){
    addHistory();
  }
  const formData = new FormData(form);
  for (let name of formData.keys()) {
    if(name.match(/^history[1-9][0-9]*?/)){
      setNewestValue(name)
    }
  }
}
async function setNewestValue(name){
  const field = form[name];
  const value = newestData[name];
  field.value = value
    ? value
      .replace(/&amp;/g,'&')
      .replace(/&lt;/g,'<')
      .replace(/&gt;/g,'>')
      .replace(/<br>/g,'\n')
    : '';

  if (autoHeights.get(field) != null) {
    autosizeResizeObserver.observe(field);
  }
}

// チャットパレット ----------------------------------------
function setChatPalette(){
  const formData = new FormData(form)
  formData.set("mode", "palette");
  formData.set("editingMode", "1");
  formData.delete("password");
  for(const key of Array.from(formData.keys())){
    if(/^imageFile\d*$/.test(key)){ formData.delete(key); }
  }
  formData.delete("unitStatusNum");
  formData.delete("unitStatusNotOutput");
  const action = form.getAttribute("action")
  const options = {
    method: 'POST',
    body: formData,
  }
  fetch(action, options)
    .then(response => response.json())
    .then(data => {
      document.getElementById('paletteDefaultProperties').value = data['properties'] || '';
      document.getElementById('palettePreset').value = data['preset'] || '';

      setDefaultStatus(data.unitStatus);
    })
}
// 追加挿入
function addChatPaletteInsert(){
  document.querySelector("#palette-insert > ul").append(createRow('palette-insert','chatPaletteInsertNum'));
}
function delChatPaletteInsert(){
  if(delRow('chatPaletteInsertNum', '#palette-insert > ul li:last-of-type')){
    setChatPalette();
  }
}
// ユニット ----------------------------------------
// 表示名・名前色
function changeNamePlate(){
  const name = form.namePlate.value || form.characterName?.value || form.aka?.value || form.monsterName?.value || form.enemyName?.value || '';
  const colors = form.nameColor.value.split(/,/);
  const color  = /^#[0-9a-zA-Z]{6}$/.test(colors[0]) ? colors[0] : '';
  form.nameColor.classList.toggle('error', colors[0] != '' && !color);
  document.querySelectorAll('#name-plate-view > span').forEach( namePlate =>{
    namePlate.textContent = name;
    namePlate.style.color = color;
  })
}
// ステータス
function setDefaultStatus(statusArray){
  if(statusArray){
    const notset = form.unitStatusNotOutput.value.split(",")

    const tbody = document.querySelector("#unit-status-default");
    tbody.innerHTML = '';
    for(let item of statusArray){
      for (const key in item) {
        if(key === 'メモ'){ continue }
        const row = document.createElement('tr');
        row.innerHTML = `
          <td>
          <th>${key}
          <td>${item[key]}
          <td><label class="check-button"><input type="checkbox" value="${key}" oninput="setStatusNotOutput()" ${notset.includes(key)?'checked':''}><span>出力しない</span><label>`;
        tbody.append(row);
      }
    }
  }
}
function setStatusNotOutput(){
  let value = '';
  const tbody = document.querySelector("#unit-status-default");
  tbody.querySelectorAll('input[type="checkbox"]').forEach(checkbox => {
    if(checkbox.checked){ value += checkbox.value+',' }
  });
  form.unitStatusNotOutput.value = value;
}
function addUnitStatus(){
  document.querySelector("#unit-status-optional").append(createRow('unit-status','unitStatusNum'));
}
function delUnitStatus(){
  delRow('unitStatusNum', '#unit-status-optional tr:last-of-type')
}
if (document.getElementById('unit-status-optional')) {
  setSortable('unitStatus', '#unit-status-optional', 'tr');
}

// 画像配置 ----------------------------------------
let imgURL = '';
let imageURLs = typeof savedImageURLs === 'object' ? savedImageURLs : {};
window.addEventListener('load', function(e) {
  if(typeof imageType !== 'undefined'){
    if(imageType === 'character'){
      setImagePosition();
      checkMainImage(form.querySelector('input[name="mainImage"]:checked')?.value);
    }
    else {
      imgURL = `./?id=${form.id.value}&mode=image&imageNo=1&cache=${form.imageUpdate.value}`;
      document.getElementById('image').style.backgroundImage = `url(${imgURL})`;
    }
  }
});

// ビューを開く
function imagePositionView(){
  document.getElementById('image-custom').style.display = 'grid';
  imageDragPointSet();
}
function imagePositionClose(){
  saveCurrentImageLayout();
  document.getElementById('image-custom').style.display = 'none';
}
// ドロップ時もファイル選択時と同じ処理でプレビューと未保存表示を更新する。
function handleImageDrop(event, imageNo = 1){
  const input = form['imageFile' + imageSuffix(imageNo)];
  const file = event.dataTransfer?.files[0];
  if(!input || input.disabled || !file){ return; }

  // プレビュー対象の先頭ファイルだけを送信する。
  const transfer = new DataTransfer();
  transfer.items.add(file);
  input.files = transfer.files;
  input.dispatchEvent(new Event('change', { bubbles: true }));
}
// プレビュー
function imagePreView(file, imageMaxSize, imageNo = 1){
  if(!file){ return; }

  if(imageType === 'character'){ switchImageLayoutConfig(imageNo); }

  delete compressedImageFiles[imageNo];
  showImageCancelButton(imageNo);

  const supported = !!imageUploadExtensions[file.type];
  if(!supported || file.size > imageMaxSize){
    const limit = imageMaxSize >= 1048576 ? (imageMaxSize / 1048576)+'MB' : (imageMaxSize / 1024)+'KB';
    const reason = supported ? `ファイルサイズが上限（${limit}）を超えています。` : 'この形式の画像はそのまま登録できません。';
    alert(reason + 'WebPへの変換を試み、必要に応じて縮小します。大きな画像は処理に時間がかかります。');
    form['imageFile' + imageSuffix(imageNo)].value = '';
  }
  prepareImage(file, imageNo, imageMaxSize);
}
function imageBlobPreview(blob, imageNo = 1){
  const blobURL = window.URL.createObjectURL(blob);

  // 古いBlob URLがある場合は破棄
  if(imageURLs[imageNo]){
    URL.revokeObjectURL(imageURLs[imageNo]);
  }

  imageURLs[imageNo] = blobURL;
  if(document.querySelector(`#image-select-buttons img[data-num="${imageNo}"]`)) {
    document.querySelector(`#image-select-buttons img[data-num="${imageNo}"]`).src = blobURL;
  }
  // 読み込み中に別の枠へ移っていたら、サムネイルだけを更新する。
  if(imageNo == editingImageNo){ setPreviewImage(imageNo); }
}
// 編集中に上限が変わったときも、圧縮済みの画像を含めて選択だけを取り消せるようにする。
function showImageCancelButton(imageNo){
  if(document.getElementById(`cancel-image-${imageNo}`)){ return; }
  const input = form['imageFile' + imageSuffix(imageNo)];
  const cancel = document.createElement('button');
  cancel.type = 'button';
  cancel.id = `cancel-image-${imageNo}`;
  cancel.textContent = '選択解除';
  cancel.onclick = () => {
    if(!saving){ cancelImageSelection(imageNo); }
  };
  (input.closest('label') || input).after(cancel);
}
function cancelImageSelection(imageNo){
  clearImageSelection(imageNo);
  URL.revokeObjectURL(imageURLs[imageNo]);
  const suffix = imageSuffix(imageNo);
  const update = form['imageUpdate' + suffix].value;
  const url = form['image' + suffix].value ? `./?id=${form.id.value}&mode=image&imageNo=${imageNo}&cache=${update}` : '';
  imageURLs[imageNo] = url;
  const thumbnail = document.querySelector(`#image-select-buttons img[data-num="${imageNo}"]`);
  if(thumbnail){ thumbnail.src = url || emptyImageURL; }
  if(imageNo == editingImageNo){ setPreviewImage(imageNo); }
}
function clearImageSelection(imageNo){
  const suffix = imageSuffix(imageNo);
  const input = form['imageFile' + suffix];
  if(input){ input.value = ''; }
  delete compressedImageFiles[imageNo];
  delete pendingImages[imageNo];
  form['imageDelete' + suffix].checked = false;
  document.getElementById(`cancel-image-${imageNo}`)?.remove();
}
// 変換しない画像も、読み込めることを確認するまで保存を待つ。
const compressedImageFiles = {};
const pendingImages = {};
async function prepareImage(file, imageNo, imageMaxSize){
  const image = new Image();
  pendingImages[imageNo] = image;
  let data = file;
  try {
    for(let scalePercent = 100; ; scalePercent -= 10){
      const url = URL.createObjectURL(data);
      try {
        image.src = url;
        await image.decode();
      }
      finally {
        URL.revokeObjectURL(url);
      }
      // 選び直し・解除後に古い処理結果を反映しない。
      if(pendingImages[imageNo] !== image){ return; }
      if(imageUploadExtensions[data.type] && data.size <= imageMaxSize){ break; }
      if(scalePercent <= 0){ throw new Error('画像サイズ超過'); }

      data = await new Promise((resolve, reject) => {
        new Compressor(data, {
          quality: 0.9,
          maxWidth: Math.max(1, image.width * scalePercent / 100),
          mimeType: 'image/webp',
          success: resolve,
          error: reject,
        });
      });
      if(pendingImages[imageNo] !== image){ return; }
      if(!data?.size || !imageUploadExtensions[data.type]){ throw new Error('画像変換失敗'); }
    }
    if(data !== file){
      const ext = imageUploadExtensions[data.type];
      compressedImageFiles[imageNo] = new File([data], `image.${ext}`, { type: data.type });
    }
    imageBlobPreview(data, imageNo);
  }
  catch {
    if(pendingImages[imageNo] !== image){ return; }
    cancelImageSelection(imageNo);
    alert(`画像${imageNo}の読み込み・変換に失敗したため、画像の選択と削除指定を解除しました。画像を選び直してください。`);
  }
  finally {
    if(pendingImages[imageNo] === image){ delete pendingImages[imageNo]; }
  }
}
// パーセンテージゲージ変更
function imagePercentBarChange(per){
  form.editingImagePercent.value = per;
  imagePosition();
}
// ポジション反映
function imagePosition(){
  const bgSize = form.editingImageFit.value;
  let configVisiblity = 'hidden';
  let backgroundSize = '100%';
  let ogpSize = '100%';
  if(bgSize === 'percentX'){
    configVisiblity = 'visible';
    backgroundSize = form.editingImagePercent.value + '%';
    ogpSize = form.editingImagePercent.value + '%';
  }
  else if(bgSize === 'percentY'){
    configVisiblity = 'visible';
    backgroundSize = 'auto ' + form.editingImagePercent.value + '%';
    ogpSize = 'auto ' + (Number(form.editingImagePercent.value) * 1.2) + '%';
  }
  else {
    configVisiblity = 'hidden';
    backgroundSize = bgSize;
    ogpSize = bgSize;
  }
  document.getElementById("image-percent-config").style.visibility = configVisiblity;
  document.querySelectorAll("#image, :is(#image-custom-frame-M,#image-custom-frame-S) > .image-custom-view").forEach((el) => {
    el.style.backgroundSize = backgroundSize;
    el.style.backgroundPositionX = form.editingImagePositionX.value + '%';
    el.style.backgroundPositionY = form.editingImagePositionY.value + '%';
  });
  document.querySelector("#image-custom-frame-O > .image-custom-view").style.backgroundSize = ogpSize;
  document.querySelector("#image-custom-frame-O > .image-custom-view").style.backgroundPositionX = form.editingImagePositionX.value + '%';
  document.querySelector("#image-custom-frame-O > .image-custom-view").style.backgroundPositionY = (Number(form.editingImagePositionY.value) * 0.9) + '%';

  document.getElementById("image-positionX").value = form.editingImagePositionX.value;
  document.getElementById("image-positionY").value = form.editingImagePositionY.value;
  
  document.getElementById("image-percent-bar").value = form.editingImagePercent.value;
}
function imagePositionNumberToRange(){
  form.editingImagePositionX.value = document.getElementById("image-positionX").value;
  form.editingImagePositionY.value = document.getElementById("image-positionY").value;
  imagePosition();
}
// 操作前後の位置・倍率を比較し、変更があればバックアップにも反映する。
function imageLayoutValues(){
  return [form.editingImagePositionX.value, form.editingImagePositionY.value, form.editingImagePercent.value].join(',');
}
function notifyImageLayoutChange(previous){
  if(previous === imageLayoutValues()){ return; }
  saveCurrentImageLayout();
  form.dispatchEvent(new Event('change'));
}
// ドラッグ処理
let dragPoint = null;
function pinchDistance(touches){
  return Math.hypot(touches[1].pageX - touches[0].pageX, touches[1].pageY - touches[0].pageY);
}
function imageDragStart(e){
  e.preventDefault();
  dragPoint ??= { layout: imageLayoutValues() };
  dragPoint.x = e.x ?? e.changedTouches[0].pageX;
  dragPoint.y = e.y ?? e.changedTouches[0].pageY;
  if(e.touches?.length > 1){ dragPoint.distance = pinchDistance(e.touches); }
}
function imageDragMove(e){
  e.preventDefault();
  if(!dragPoint){ return; }
  const touches = e.touches || e.changedTouches || [];
  // スマホ拡大縮小
  if (touches.length > 1) {
    const distance = pinchDistance(touches);
    const gap = distance - (dragPoint.distance ?? distance);
    dragPoint.distance = distance;
    if(gap === 0){ return; }

    const obj = form.editingImagePercent;
    obj.value = Math.max(0, Number(obj.value) + Math.sign(gap) * 5);
    imageDragPointSet();
    imagePosition();
  }
  // ドラッグ移動
  else {
    const objX = form.editingImagePositionX;
    const objY = form.editingImagePositionY;
    const x = e.x ?? e.changedTouches[0].pageX;
    const y = e.y ?? e.changedTouches[0].pageY;
    if(Number.isFinite(pointWidth)){ objX.value = Number(objX.value) + (dragPoint.x - x) * pointWidth; }
    if(Number.isFinite(pointHeight)){ objY.value = Number(objY.value) + (dragPoint.y - y) * pointHeight; }
    dragPoint.x = x;
    dragPoint.y = y;
    imagePosition();
  }
}
function imageDragEnd(){
  if(!dragPoint){ return; }
  const previous = dragPoint.layout;
  dragPoint = null;
  notifyImageLayoutChange(previous);
}
function imageDragPointSet(){
  const img = new Image();
  const url = imgURL;
  img.src = url;
  img.onload = function() {
    if(url !== imgURL){ return; }
    const type = form.editingImageFit.value;
    const ratio = Number(form.editingImagePercent.value) / 100;
    const imgWidth  = img.width;
    const imgHeight = img.height;
    const boxWidth  = document.getElementById('image-custom-frame-M').offsetWidth  || 350;
    const boxHeight = document.getElementById('image-custom-frame-M').offsetHeight || 567;
    let viewWidth  = boxWidth;
    let viewHeight = boxHeight;
    if     (type === 'percentX'){
      viewWidth  = boxWidth * ratio;
      viewHeight = boxWidth * ratio * (imgHeight / imgWidth);
    }
    else if(type === 'percentY'){
      viewWidth  = boxHeight * ratio * (imgWidth / imgHeight);
      viewHeight = boxHeight * ratio;
    }
    else if(type === 'unset'){
      viewWidth  = imgWidth;
      viewHeight = imgHeight;
    }
    else if(type === 'cover'){
      if(boxWidth/boxHeight > imgWidth/imgHeight){
        viewWidth = boxWidth;
        viewHeight = boxWidth * (imgHeight / imgWidth);
      }
      else {
        viewWidth  = boxHeight * (imgWidth / imgHeight);
        viewHeight = boxHeight;
      }
    }
    else if(type === 'contain'){
      if(boxWidth/boxHeight < imgWidth/imgHeight){
        viewWidth = boxWidth;
        viewHeight = boxWidth * (imgHeight / imgWidth);
      }
      else {
        viewWidth  = boxHeight * (imgWidth / imgHeight);
        viewHeight = boxHeight;
      }
    }
    pointWidth  = 100 / (viewWidth  - boxWidth);
    pointHeight = 100 / (viewHeight - boxHeight);
  }
}
// セリフプレビュー
function wordsPreView(){
  let words = form.editingWords.value;
  words = words.replace(/[|｜](.+?)《(.+?)》/g, '<ruby><rp>｜</rp>$1<rp>《</rp><rt>$2</rt><rp>》</rp></ruby>')
               .replace(/《《(.+?)》》/g, '<span class="text-em">$1</span>')
               .replace(/“/g, '〝')
               .replace(/”/g, '〟')
               .replace(/^([「『（〝])/gm, '<span class="brackets">$1</span>')
               .replace(/(.+?(?:[，、。？」』）〟]|$))/g, '<span>$1</span>')
               .replace(/\n<span>　/g, '\n<span>')
               .replace(/\n/g, '<br>');
  
  const wObj = document.getElementById('words-preview');
  wObj.innerHTML = words;
  
  wObj.style.left   = form.editingWordsX.value === '左' ? '0' : '';
  wObj.style.right  = form.editingWordsX.value === '右' || !form.editingWordsX.value ? '0' : '';
  wObj.style.top    = form.editingWordsY.value === '上' || !form.editingWordsY.value ? '0' : '';
  wObj.style.bottom = form.editingWordsY.value === '下' ? '0' : '';
  
  document.getElementById('image-copyright-preview').textContent = form.editingImageCopyright.value;
}

// 画像プレビュー切替
let editingImageNo = Number(form.mainImage?.value || 1);

function setImagePosition() {
  editingImageNo = Number(form.mainImage?.value || 1);
  loadImageLayout(editingImageNo);
  setPreviewImage(editingImageNo);
  imagePosition();
  document.querySelectorAll("#image-select-buttons img").forEach(obj => {
    obj.classList.toggle('selected', obj.dataset.num == editingImageNo);
  });
}
function imageSuffix(imageNo){
  return imageNo == 1 ? '' : imageNo;
}
function getSavedImageURL(imageNo) {
  if(typeof imageURLs === 'undefined'){ return ''; }
  return imageURLs[imageNo] || '';
}
function setPreviewImage(imageNo) {
  imageNo = Number(imageNo || 1);

  const url = imageURLs[imageNo] || '';

  const backgroundImage = url ? `url("${url}")` : '';

  const imageBox = document.getElementById('image');
  if(imageBox){
    imageBox.style.backgroundImage = backgroundImage;
  }

  document.querySelectorAll('.image-custom-view').forEach((obj) => {
    obj.style.backgroundImage = backgroundImage;
  });

  // imageDragPointSet() が参照する現在画像URL
  imgURL = url || '';

  if(imageType === 'character'){
    if(imgURL){
      // 画像がある場合のみ、ドラッグ基準点を再計算
      imageDragPointSet();
    }
    // 現在フォームに入っているレイアウト設定をプレビューへ反映
    imagePosition();

    // 著作権表示・セリフ表示も更新
    wordsPreView();
  }

}
function saveCurrentImageLayout(){
  const suffix = imageSuffix(editingImageNo);
  form[`imageFit${suffix}`].value          = form.editingImageFit.value;
  form[`imagePercent${suffix}`].value      = form.editingImagePercent.value;
  form[`imagePositionX${suffix}`].value    = form.editingImagePositionX.value;
  form[`imagePositionY${suffix}`].value    = form.editingImagePositionY.value;
  form[`imageCopyright${suffix}`].value    = form.editingImageCopyright.value;
  form[`imageCopyrightURL${suffix}`].value = form.editingImageCopyrightURL.value;
  form[`words${suffix}`].value  = form.editingWords.value;
  form[`wordsX${suffix}`].value = form.editingWordsX.value;
  form[`wordsY${suffix}`].value = form.editingWordsY.value;
}
function loadImageLayout(imageNo){
  const suffix = imageSuffix(imageNo);
  form.editingImageFit.value          = form[`imageFit${suffix}`].value || 'cover';
  form.editingImagePercent.value      = form[`imagePercent${suffix}`].value || 200;
  form.editingImagePositionX.value    = form[`imagePositionX${suffix}`].value || 50;
  form.editingImagePositionY.value    = form[`imagePositionY${suffix}`].value || 50;
  form.editingImageCopyright.value    = form[`imageCopyright${suffix}`].value || '';
  form.editingImageCopyrightURL.value = form[`imageCopyrightURL${suffix}`].value || '';
  form.editingWords.value  = form[`words${suffix}`].value || '';
  form.editingWordsX.value = form[`wordsX${suffix}`].value || '';
  form.editingWordsY.value = form[`wordsY${suffix}`].value || '';
}
function switchImageLayoutConfig(imageNo){
  saveCurrentImageLayout();

  editingImageNo = Number(imageNo);
  loadImageLayout(editingImageNo);
  setPreviewImage(editingImageNo);  
  document.querySelectorAll("#image-select-buttons img").forEach(obj => {
    obj.classList.toggle('selected', obj.dataset.num == imageNo);
  });
}
// メイン画像変更
function checkMainImage(imageNo){
  document.querySelectorAll(`#image-select-buttons input[name^="imageHide"]`).forEach(obj => {
    obj.disabled = false;
  });
  if(imageNo){
    const hide = form["imageHide"+imageSuffix(imageNo)];
    hide.checked = false;
    hide.disabled = true;
  }
}
// カラーカスタム ----------------------------------------
function changeColor(){
  let hH = Number(form.colorHeadBgH.value);
  let hS = Number(form.colorHeadBgS.value);
  let hL = Number(form.colorHeadBgL.value);
  let bH = Number(form.colorBaseBgH.value);
  let bS = Number(form.colorBaseBgS.value);
  document.getElementById('colorHeadBgHValue').textContent = hH;
  document.getElementById('colorHeadBgSValue').textContent = hS;
  document.getElementById('colorHeadBgLValue').textContent = hL;
  document.getElementById('colorBaseBgHValue').textContent = bH;
  document.getElementById('colorBaseBgSValue').textContent = bS;
  
  document.documentElement.style.setProperty('--box-head-bg-color-h', hH            );
  document.documentElement.style.setProperty('--box-head-bg-color-s', hS+'%'        );
  document.documentElement.style.setProperty('--box-head-bg-color-l', hL+'%'        );
  document.documentElement.style.setProperty('--box-base-bg-color-h', bH            );
  document.documentElement.style.setProperty('--box-base-bg-color-s', (bS*0.7)+'%'  );
  document.documentElement.style.setProperty('--box-base-bg-color-l', (100-bS/6)+'%');
  document.documentElement.style.setProperty('--box-base-bg-color-d', 15+'%'        );

  const colorSample = document.querySelector('#section-color');
  colorSample.style.setProperty('--box-head-bg-color-h', hH            );
  colorSample.style.setProperty('--box-head-bg-color-s', hS+'%'        );
  colorSample.style.setProperty('--box-head-bg-color-l', hL+'%'        );
  colorSample.style.setProperty('--box-base-bg-color-h', bH            );
  colorSample.style.setProperty('--box-base-bg-color-s', (bS*0.7)+'%'  );
  colorSample.style.setProperty('--box-base-bg-color-l', (100-bS/6)+'%');
  colorSample.style.setProperty('--box-base-bg-color-d', 15+'%'        );
}
function setDefaultColor(){
  form.colorHeadBgH.value = 225;
  form.colorHeadBgS.value =   9;
  form.colorHeadBgL.value =  65;
  form.colorBaseBgH.value = 235;
  form.colorBaseBgS.value =   0;
  changeColor();
}

// JSON出力 ----------------------------------------
function exportAsJson() {
  const formData = new FormData(form);
  const o = Object.fromEntries(formData.entries());
  delete o.mode;
  delete o._token;
  delete o.id;
  delete o.pass;
  delete o.mainImage;
  delete o.editingImageRevision;
  for(const key of Object.keys(o)){
    if(/^imageFile\d*$/.test(key) || /^image(?:Update)?\d*$/.test(key)){ delete o[key]; }
  }
  const json = JSON.stringify(o);

  const jsonUrl = window.URL.createObjectURL(new Blob([json], {type: 'text/json;charset=utf-8;'}));

  function downloadFile(title, url) {
    const a = document.createElement('a');
    document.body.appendChild(a);
    a.download = title;
    a.href = url;
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  }

  downloadFile('data.json', jsonUrl);
}

// セクション選択 ----------------------------------------
let opendSection = {};
function sectionSelect(id){
  document.querySelectorAll('article > form > section[id^="section"]').forEach( obj => {
    obj.style.display = 'none';
  });
  document.getElementById('section-'+id).style.display = 'block';
  window.scrollTo({ top:0 });
  if(id === 'palette'){ changeNamePlate(); setChatPalette() }
  if(id === 'color'){
    if(!opendSection.color){ setFonts(); }
    changeNameFont();
  }
  opendSection[id] = true;
}

// 目次 ----------------------------------------
(() => {
  /** @var {Array.<{index: int, node: HTMLElement, title: string}>} */
  const contents = [];
  document.querySelectorAll('.in-toc').forEach(
      /** @param {HTMLElement} node */node => {
        const title = node.dataset.contentTitle ?? node.textContent;
        contents.push({index: contents.length, node, title});
      }
  );

  if (contents.length > 0) {
    const tocNode = document.createElement('div');
    tocNode.classList.add('toc-root', 'color-set');

    const ul = document.createElement('ul');
    ul.classList.add('content-list');
    tocNode.appendChild(ul);

    let lastHighlighterHandle;

    const onUpdate = x => {
      setTimeout(
          () => document.dispatchEvent(new Event('update-toc')),
          1
      );
    };

    /**
     * @return {HTMLElement}
     */
    function getContainerByContentNode(node) {
      return node.tagName.match(/^(h[1-6]|dt|summary)$/i) ? node.parentNode : node;
    }

    for (const content of contents) {
      const li = document.createElement('li');
      li.dataset.index = content.index.toString();
      li.textContent = content.title;
      li.addEventListener(
          'click',
          (node => {
            return () => {
              const targetY = node.getBoundingClientRect().top + window.scrollY - document.getElementById('header-menu').clientHeight - 30;
              const distanceY = Math.abs(targetY - window.scrollY);
              window.scrollTo({
                top: targetY,
                left: 0,
                behavior: 'smooth'
              });

              if (lastHighlighterHandle != null) {
                clearTimeout(lastHighlighterHandle);
                lastHighlighterHandle = null;
              }

              lastHighlighterHandle = setTimeout(
                  () => {
                    const container = getContainerByContentNode(node);

                    container.classList.remove('highlight-once');

                    setTimeout(
                        () => {
                          container.classList.add('highlight-once');
                        },
                        1
                    );
                  },
                  distanceY / 2
              );
            };
          })(content.node)
      );

      new MutationObserver(onUpdate).observe(
          getContainerByContentNode(content.node),
          {attributes: true}
      );

      ul.appendChild(li);
    }

    document.addEventListener(
        'update-toc',
        () => {
          let numberOfHiddenContents = 0;

          for (const content of contents) {
            const visible = content.node.getBoundingClientRect().height > 0;
            ul.querySelector(`li[data-index="${content.index}"]`).classList.toggle('hidden', !visible);

            if (!visible) {
              numberOfHiddenContents++;
            }
          }

          tocNode.classList.toggle('hidden', numberOfHiddenContents === contents.length);
        }
    );
    document.dispatchEvent(new Event('update-toc'));

    {
      const sectionIds = [];

      for (const content of contents) {
        const section = content.node.closest('article > form > section[id]');

        if (section == null || sectionIds.includes(section.id)) {
          continue;
        }

        sectionIds.push(section.id);
      }

      for (const id of sectionIds) {
        new MutationObserver(onUpdate).observe(document.getElementById(id), {attributes: true});
      }
    }

    new MutationObserver(onUpdate).observe(document.body, {attributes: true});

    document.querySelector('body').appendChild(tocNode);
  }
})();

// セレクトorインプット ----------------------------------------
function selectInputCheck(select){
  const name = select.name.replace(/Select$/,'');
  const input = select.nextElementSibling;
  const isFreeInput = select.selectedOptions[0]?.dataset.free === 'input';

  // 最初に自由記入を選んだときだけ、保存済みの値を入力欄に引き継ぐ。
  if(isFreeInput && !input.dataset.freeRestored){
    const savedOption = select.querySelector('option[data-free="fixed"]');
    if(savedOption && input.value === ''){ input.value = savedOption.value; }
    input.dataset.freeRestored = '1';
  }

  select.parentNode.classList.toggle('free', isFreeInput);
  select.name = isFreeInput ? name+'Select' : name;
  input.name = isFreeInput ? name : name+'Free';
}

// 入力欄拡張 ----------------------------------------
function resizeTextarea(textarea) {
  const previousOverflowY = textarea.style.overflowY;

  textarea.style.overflowY = 'hidden';
  textarea.style.height = 'auto';

  const style = getComputedStyle(textarea);
  const borderHeight =
    parseFloat(style.borderTopWidth) + parseFloat(style.borderBottomWidth);
  const requiredHeight = textarea.scrollHeight + borderHeight;

  textarea.style.height = `min(${requiredHeight}px, var(--textarea-max-height), var(--autosize-limit))`;
  textarea.style.overflowY = previousOverflowY;
}

const autosizeSelector = '.autosize textarea, textarea.autosize';
const autoHeights = new WeakMap();
const autosizeResizeObserver = new ResizeObserver((entries, observer) => {
  for (const { target, contentRect } of entries) {
    if (contentRect.width === 0) continue;

    observer.unobserve(target);
    autosizeUpdate(target);
  }
});

function autosizeUpdate(textarea) {
  if (autoHeights.get(textarea) !== textarea.style.height) return;

  resizeTextarea(textarea);
  autoHeights.set(textarea, textarea.style.height);
}

function initAutosize(textarea) {
  if (autoHeights.get(textarea) === null) return;

  autosizeResizeObserver.observe(textarea);
  if (autoHeights.has(textarea)) return;

  autoHeights.set(textarea, textarea.style.height);

  const onInput = () => autosizeUpdate(textarea);
  textarea.addEventListener('input', onInput);

  const observer = new MutationObserver(() => {
    if (autoHeights.get(textarea) === textarea.style.height) return;

    autoHeights.set(textarea, null);
    autosizeResizeObserver.unobserve(textarea);
    textarea.removeEventListener('input', onInput);
    observer.disconnect();
  });

  observer.observe(textarea, {
    attributes: true,
    attributeFilter: ['style'],
  });
}

document.querySelectorAll(autosizeSelector).forEach(initAutosize);

new MutationObserver(records => {
  for (const { addedNodes, removedNodes } of records) {
    for (const node of removedNodes) {
      if (!(node instanceof Element) || form.contains(node)) continue;

      if (node.matches('textarea')) autosizeResizeObserver.unobserve(node);
      node.querySelectorAll('textarea').forEach(textarea => autosizeResizeObserver.unobserve(textarea));
    }

    for (const node of addedNodes) {
      if (!(node instanceof Element) || !form.contains(node)) continue;

      if (node.matches(autosizeSelector)) initAutosize(node);
      node.querySelectorAll(autosizeSelector).forEach(initAutosize);
    }
  }
}).observe(form, { childList: true, subtree: true });

// 表示／非表示 ----------------------------------------
function view(viewId){
  let value = document.getElementById(viewId).style.display;
  document.getElementById(viewId).style.display = (value === 'none') ? '' : 'none';
}

// ラジオボタン解除 ----------------------------------------
document.querySelectorAll('input[type="radio"].deselectable').forEach(radioButton => {
  let label = radioButton.closest(`label`);

  if(label){
    label.addEventListener("mouseup", ()=>{
      if(radioButton.checked){
        clearRadioButton(radioButton)
      }
    });
  }
  else {
    radioButton.addEventListener("mouseup", ()=>{
      if(radioButton.checked){
        clearRadioButton(radioButton)
      }
    });
  }
});
function clearRadioButton(radioButton) {
  setTimeout(()=>{
    radioButton.checked = false;
    radioButton.dispatchEvent(new Event('input'));
  },100)
}

// 行作成 ----------------------------------------
function createRow(name, numNodeName, max = null, replaceText = 'TMPL'){
  let num = Number(form[numNodeName].value) + 1;
  if(max && num > max){ return ''; }
  let row = document.getElementById(name+'-template').content.firstElementChild.cloneNode(true);
  row.id = idNumSet(name+'-row');
  row.innerHTML = row.innerHTML.replaceAll(replaceText, num);
  form[numNodeName].value = num;
  form.dispatchEvent(new Event('change'));
  return row;
}

// 行削除 ----------------------------------------
function delRow(numNodeName, targetSelector, min = 0, initialText){
  let num = Number(form[numNodeName].value);
  if(num <= min){ return false; }
  if(!delRowNode(targetSelector,initialText)){ return false; }
  num--;
  form[numNodeName].value = num;
  form.dispatchEvent(new Event('change'));
  return true;
}
function delRowNode(targetSelector, initialText){
  const targetNode = document.querySelector(targetSelector);
  let hasValue = false;
  for (const node of targetNode.querySelectorAll(`input:not([type=hidden]), select, textarea`)){
    if(node.readOnly){ continue; }
    if(node.type === 'checkbox' || node.type === 'radio'){
      if(node.checked) { hasValue = true; break; }
    }
    else {
      if(node.value !== '' && !(initialText && node.value === initialText)){
        hasValue = true; break;
      }
    }
  }
  if(hasValue){
    if (!confirm(delConfirmText)){ return false; }
  }
  targetNode.remove();
  return true;
}

// 行ソート ----------------------------------------
function setSortable(namePrefix, targetSelector, rowElement = '', addReplace, nextFunction){
  console.log(`setSortable('${namePrefix}','${targetSelector}','${rowElement}')`)
  if(!document.querySelector(targetSelector)){
    console.error(`'${targetSelector}'がありません。`);
    return;
  }
  const regExp = new RegExp(`^(${namePrefix})[0-9]+(.*)$`);
  let sortable = Sortable.create(document.querySelector(targetSelector), {
    dataIdAttr: 'id',
    animation: 150,
    handle: '.handle',
    filter: '.ignore-sort,thead,tfoot,template',
    onUpdate: () => {
      let num = 1;
      for(let id of sortable.toArray()) {
        const row = document.querySelector(`${rowElement}#${id}`);
        if(!row) continue;
        replaceSortedNames(row,num,regExp);
        if(addReplace){ addReplace(row,num,regExp); }
        num++;
      }
      if(nextFunction){ nextFunction(); }
      form.dispatchEvent(new Event('change'));
    }
  });
}
function replaceSortedNames(row, num, regExp, attr = 'name'){
  row.querySelectorAll(`[${attr}]`).forEach(inputField => {
    const beforeName = inputField.getAttribute(attr);
    const afterName = beforeName.replace(regExp, `$1${num}$2`);
    inputField.setAttribute(attr, afterName)
  });
}
// 可視行の背景色をセット ----------------------------------------
function stylizeVisibleRows(rows){
  let num = 1;
  rows.forEach(row => {
    if(row.style.display !== 'none'){
      row.style.backgroundColor = (num % 2 == 1) ? 'transparent' : 'var(--box-even-rows-bg-color)';
      num++;
    }
  });
}
// 連番ID生成 ----------------------------------------
function idNumSet (id,after){
  let num = 1;
  after ||= '';
  while(document.getElementById(id+num+after)){
    num++;
  }
  return id+num+after;
}

// 数値化（有効でないなら0） ----------------------------------------
function toNumber(value) {
  const num = Number(value);
  return String(value).trim() !== '' && Number.isFinite(num) ? num : 0;
}

// 数値3桁区切り ----------------------------------------
function commify(num) {
  return String(num).replace(/([0-9]{1,3})(?=(?:[0-9]{3})+(?![0-9]))/g, "$1,");;
}

// 数値の前に+を足す ----------------------------------------
function formatNumber(num){
  if (!num) return ""; // 0やnullは空文字
  return Number(num) > 0 ? `+${num}` : `${num}`;
}

// 先頭を大文字 ----------------------------------------
function ucfirst(str){
  return str.charAt(0).toUpperCase() + str.slice(1);
}
// ケース変換 ----------------------------------------
function camelToKebab(str) {
  return str
    .replace(/([a-z0-9])([A-Z])/g, "$1-$2")
    .toLowerCase();
}
// 安全なeval ----------------------------------------
function safeEval(text){
  if     (text === '') { return 0; }
  else if(text.match(/[^0-9,\+\-\*\/\(\) ]/)){ return NaN; }
  
  text = text.replace(/(^,|,$)/g,"").replace(/,([0-9]{3}(?![0-9]))/g, "$1");

  try { return Number( Function('"use strict";return (' + text + ')')() ); } 
  catch (e) { return NaN; }
}

// JSON取得 ----------------------------------------
function getYtsheetJSON(url){
  return new Promise(resolve => {
    fetch(url+'&mode=json')
    .then(response => {
      if (!response.ok) {
        console.error('response.ok:', response.ok);
        console.error('esponse.status:', response.status);
        console.error('esponse.statusText:', response.statusText);
        throw new Error(response.statusText);
      }
      return response.json();
    })
    .then(data => {
      if(data[`result`] === 'OK'){
        resolve(data);
      }
    })
    .catch(error => {
      alert(`データが正常に取得できませんでした。\nたとえば、以下の理由が考えられます。
  ・URLが間違っている
  ・対象のサーバーに不具合が発生している
  ・アクセスが認められていない
\n${error}`);
    });
  });
}

// 読込完了 ----------------------------------------
function deleteLoadingArea() {
  const loadingArea = document.getElementById('loading');
  if (loadingArea) {
    loadingArea.remove();
  }
}

// インポート ----------------------------------------
window.addEventListener('load', () => {
  const button = document.getElementById('button-to-import-from-clipboard');

  if (button != null) {
    button.addEventListener('click', async () => {
      button.disabled = true;

      let errorMessage;

      try {
        const text = await navigator.clipboard.readText();

        if (URL.canParse(text)) {
          const url = new URL(text);
          if (url.protocol === 'http:' || url.protocol === 'https:') {
            /** @var {HTMLFormElement} */
            const formObj = document.getElementById('form-to-import-from-url');

            formObj.querySelector('[name=url]').value = url.toString();
            formObj.submit();
          } else {
            errorMessage = "無効な形式のURLです。";
          }
        } else {
          let json;

          try {
            const data = JSON.parse(text);
            json = JSON.stringify(data);
          } catch {
            errorMessage = "クリップボードの内容がURLでもJSONでもありません。";
          }

          if (errorMessage == null) {
            /**
             * @param {string} name
             * @param {string} value
             * @return {HTMLInputElement}
             */
            function createParameter(name, value) {
              const input = document.createElement('input');
              input.setAttribute('name', name);
              input.setAttribute('value', value);
              input.setAttribute('type', 'hidden');
              return input;
            }

            const formObj = document.createElement('form');
            formObj.setAttribute('method', 'post');
            formObj.setAttribute('action', './');
            formObj.appendChild(createParameter('mode', 'edit'));
            formObj.appendChild(createParameter('overwrite', '1'));
            formObj.appendChild(createParameter('id', form.id.value));
            if (form.pass != null) {
              formObj.appendChild(createParameter('pass', form.pass.value));
            }
            formObj.appendChild(createParameter('json', json));
            formObj.style.display = 'none';

            document.querySelector('body').appendChild(formObj);
            formObj.submit();
          }
        }
      } catch (error) {
        if (error.name === 'NotAllowedError') {
          errorMessage = "Read permission denied.";
        } else {
          throw error;
        }
      } finally {
        if (errorMessage != null) {
          alert(errorMessage);
        }

        button.disabled = false;
      }
    });

    button.disabled = false;
  }
});
