const themeSwitch = document.querySelector('.theme-switch');
const garden = document.querySelector('#garden');

themeSwitch.hidden = false;
for (const button of themeSwitch.querySelectorAll('button')) {
  button.addEventListener('click', () => {
    const theme = button.dataset.theme;
    const label = theme === 'light' ? 'светлой' : 'тёмной';
    garden.src = 'assets/home_' + theme + '.webp';
    garden.alt = 'Главная Sprout в ' + label + ' теме. В спальне два растения, одно из них пора полить.';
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
