const themeSwitch = document.querySelector('.theme-switch');
const garden = document.querySelector('#garden');

const lightAlt = garden.alt;
const lightImage = garden.src;
const darkImage = new URL('home_dark.webp', lightImage).href;

themeSwitch.hidden = false;
for (const button of themeSwitch.querySelectorAll('button')) {
  button.addEventListener('click', () => {
    const dark = button.dataset.theme === 'dark';
    garden.src = dark ? darkImage : lightImage;
    garden.alt = dark ? garden.dataset.darkAlt : lightAlt;
    for (const option of themeSwitch.querySelectorAll('button')) {
      option.setAttribute('aria-pressed', String(option === button));
    }
  });
}

// Without scripting each step shows its own screenshot in the open disclosure.
const demo = document.querySelector('.demo');
const steps = document.querySelectorAll('.steps details');
function showStep(selected) {
  if (getComputedStyle(demo).display !== 'none') {
    for (const step of steps) {
      if (step !== selected) step.open = false;
    }
  }
  demo.querySelector('img').src = selected.querySelector('img').src;
}

for (const step of steps) {
  step.addEventListener('toggle', () => {
    if (step.open) showStep(step);
  });
}
showStep(document.querySelector('.steps details[open]') || steps[0]);
demo.hidden = false;
document.querySelector('.features').classList.add('interactive');
