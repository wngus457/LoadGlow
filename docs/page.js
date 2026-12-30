const root = document.documentElement
const slider = document.querySelector('#load')

// How much color shows at a distance from the middle of an icon. Same as glowStrength in App.swift.
const glowStrength = (distance, level) => Math.min(Math.max((level * 1.4 - distance) / 0.4, 0), 1)

function glow(name, level) {
  const [inner, outer] = document.querySelectorAll(`#${name}-glow stop`)
  const from = Math.max(level * 1.4 - 0.4, 0), to = Math.min(level * 1.4, 1)
  inner.setAttribute('offset', from)
  inner.setAttribute('stop-opacity', glowStrength(from, level))
  outer.setAttribute('offset', to)
  outer.setAttribute('stop-opacity', glowStrength(to, level))
  root.style.setProperty(`--${name}-load`, level)
  const text = `${Math.round(level * 100)}%`
  for (const reading of document.querySelectorAll(`[data-reading=${name}]`)) reading.textContent = text
  return text
}

/** `load` goes from 0, idle, to 1, busy. */
function show(load) {
  const cpu = glow('cpu', 0.08 + 0.89 * load), memory = glow('memory', 0.31 + 0.6 * load)
  const lit = Math.ceil(load * 4)
  document.querySelectorAll('#tokens .token').forEach((token, index) => token.classList.toggle('lit', index < lit))
  slider.value = load * 100
  slider.setAttribute('aria-valuetext', `CPU ${cpu}, ${slider.dataset.memory} ${memory}`)
}

// The load rises once when the page opens, unless the visitor moves it first.
let rising = !matchMedia('(prefers-reduced-motion: reduce)').matches
slider.addEventListener('input', () => { rising = false; show(slider.value / 100) })
if (rising) {
  let start
  show(0)
  requestAnimationFrame(function rise(now) {
    if (!rising) return
    start ??= now
    const time = Math.min((now - start) / 1800, 1)
    show(0.7 * (1 - (1 - time) ** 3))
    if (time < 1) requestAnimationFrame(rise)
  })
} else {
  show(0.7)
}

// Lights the part of the panel that the text in the middle of the window describes.
const panel = document.querySelector('.panel')
const middle = new IntersectionObserver(entries => {
  for (const { target, isIntersecting } of entries) {
    target.classList.toggle('current', isIntersecting)
    if (isIntersecting) panel.dataset.part = target.dataset.part
  }
}, { rootMargin: '-50% 0px -50% 0px' })
document.querySelectorAll('[data-part]').forEach(part => middle.observe(part))

const copy = document.querySelector('.copy')
copy.addEventListener('click', async () => {
  const label = copy.textContent
  if (label === copy.dataset.copied) return
  await navigator.clipboard.writeText(document.querySelector('pre').textContent)
  copy.textContent = copy.dataset.copied
  setTimeout(() => { copy.textContent = label }, 2000)
})
