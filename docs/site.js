'use strict';

const english = new URLSearchParams(location.search).get('lang') === 'en';
const language = document.querySelector('#language');
if (english) {
  document.documentElement.lang = 'en';
  document.title = 'ScreenNest — Display controls for the Mac menu bar';
  document.querySelector('meta[name="description"]').content =
    'Disconnect and restore individual external displays, save brightness levels and preview display modes. Free and open source for macOS.';
  for (const el of document.querySelectorAll('[data-en]')) el.textContent = el.dataset.en;
  for (const el of document.querySelectorAll('[data-href]')) el.href = el.dataset.href;
  for (const el of document.querySelectorAll('[data-label]')) {
    el.setAttribute('aria-label', el.dataset.label);
    if (el.title) el.title = el.dataset.label;
  }
  document.querySelector('[data-local]').href = '?lang=en';
  language.hreflang = 'zh-Hans';
  language.querySelector('span').textContent = '简体中文';
}
function linkLanguage() {
  language.href = (english ? './' : '?lang=en') + location.hash;
}
linkLanguage();
window.addEventListener('hashchange', linkLanguage);

// All demo controls operate on this illustration only.
const demo = document.querySelector('.demo');
const toggle = document.querySelector('#toggle');
const external = document.querySelector('#studio');
const sliders = demo.querySelectorAll('input');
function preview(slider) {
  const value = slider.value + '%';
  slider.nextElementSibling.textContent = value;
  slider.parentElement.nextElementSibling.value = value;
  slider.parentElement.style.setProperty('--position', value);
  slider.style.setProperty('--level', value);
  slider.setAttribute('aria-valuetext', value);
}
function apply(slider) {
  demo.style.setProperty('--' + slider.id, 0.13 + slider.valueAsNumber * 0.0105);
}
function connected(on) {
  demo.classList.toggle('disconnected', !on);
  toggle.setAttribute('aria-checked', String(on));
  external.disabled = !on;
}
function resetDemo() {
  connected(true);
  for (const slider of sliders) {
    slider.value = slider.defaultValue;
    preview(slider);
    apply(slider);
  }
}
toggle.addEventListener('click', () => connected(external.disabled));
document.querySelector('#reset').addEventListener('click', resetDemo);
for (const slider of sliders) {
  slider.addEventListener('input', () => preview(slider));
  slider.addEventListener('change', () => apply(slider));
}
resetDemo();
demo.querySelector('.controls').hidden = false;

const topics = [...document.querySelectorAll('.topics details')];
const screenshot = document.querySelector('#screenshot');
const shots = [
  ['displays', '屏栖菜单，内屏和两台外接屏分别列出', 'The menu lists a built-in display and two monitors'],
  ['brightness', '外接屏的亮度滑块预览 72%', 'Live preview at 72% external brightness'],
  ['refresh', '刷新率菜单中选中了 144 Hz', 'Refresh rate menu with 144 Hz selected'],
];
function showShot(index) {
  const [file, zh, en] = shots[index];
  const url = 'assets/readme/' + file + (english ? '-en.jpg' : '-zh-Hans.jpg');
  screenshot.alt = english ? en : zh;
  screenshot.src = url;
  document.querySelector('#preview').href = url;
}
showShot(0);
for (const [index, topic] of topics.entries()) {
  topic.addEventListener('toggle', () => {
    if (!topic.open) return;
    for (const other of topics) if (other !== topic) other.open = false;
    showShot(index);
  });
}
