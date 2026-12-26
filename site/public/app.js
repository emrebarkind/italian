const $ = (id) => document.getElementById(id)
const el = (tag, props = {}, ...kids) => {
  const node = Object.assign(document.createElement(tag), props)
  node.append(...kids)
  return node
}

/* ---------- waiting list ---------- */
const forms = [...document.querySelectorAll('form.join')]
const notes = {
  'invalid-email': 'That address looks incomplete. Check it and try again.',
  'too-many': 'Too many tries from this connection. Wait ten minutes and try again.',
  failed: 'Your address was not saved. Check your connection and try again.',
}

function showJoined(email, from) {
  document.documentElement.classList.add('joined')
  for (const form of forms) {
    const done = el('p', { className: 'done', tabIndex: -1 }, 'You’re on the waitlist.',
      el('span', { textContent: `We’ll write to ${email} when Gatto is on the App Store.` }))
    form.replaceChildren(done)
    if (form === from) done.focus()
  }
}

for (const form of forms) {
  const note = form.querySelector('.note')
  const button = form.querySelector('button')
  const input = form.elements.email
  const calm = [...note.childNodes]
  const fail = (key) => {
    note.classList.add('wrong')
    note.textContent = notes[key] ?? notes.failed
    if (key === 'invalid-email') { input.setAttribute('aria-invalid', 'true'); input.focus() }
  }
  input.addEventListener('input', () => {
    if (!note.classList.contains('wrong')) return
    note.classList.remove('wrong')
    note.replaceChildren(...calm)
    input.removeAttribute('aria-invalid')
  })
  form.addEventListener('submit', async (event) => {
    event.preventDefault()
    const email = input.value.trim()
    if (!email || !input.checkValidity()) return fail('invalid-email')
    button.disabled = true
    try {
      const response = await fetch(form.action, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email, website: form.elements.website.value }),
      })
      if (response.ok) return showJoined(email, form)
      fail((await response.json().catch(() => ({}))).error)
    } catch {
      fail('failed')
    } finally {
      button.disabled = false
    }
  })
}

/* ---------- the bakery: the app's first role-play, with word tiles ---------- */
const frame = $('frame')
const pictures = Object.fromEntries(['b0', 'bR4', 'bP2', 'bC', 'bE'].map((name) => {
  const img = el('img', { alt: '', width: 780, height: 1204 })
  frame.append(img)
  return [name, img]
}))
const showPicture = (name) => {
  for (const [key, img] of Object.entries(pictures)) img.classList.toggle('on', key === name)
}
new IntersectionObserver((seen, watcher) => {
  if (!seen.some((s) => s.isIntersecting)) return
  watcher.disconnect()
  for (const [name, img] of Object.entries(pictures)) img.src = `/img/bakery-${name}.webp`
}, { rootMargin: '600px' }).observe(frame)

let pizza = false
const steps = [
  () => ({ picture: 'b0', says: 'Buonasera! Mi dica.', means: 'Good evening! What can I get you?',
    tiles: ['per favore', 'grazie', 'Vorrei', 'del pane'],
    right: ['Vorrei|del pane|per favore', 'per favore|Vorrei|del pane'],
    hint: 'Ask for some bread, please. Start with “Vorrei”, I’d like.' }),
  () => ({ picture: 'b0', says: 'Eh… il pane è finito! Ho le rosette, o la pizza bianca. Cosa preferisce?',
    means: 'The bread is gone! I have rosette, or pizza bianca. Which do you prefer?', choose: true }),
  () => ({ picture: 'b0', says: 'Quante?', means: 'How many? Four people are coming.',
    ...(pizza
      ? { tiles: ['pizza bianca', 'due', 'Vorrei', 'pizze bianche'], right: ['Vorrei|due|pizze bianche'],
          hint: 'Two is enough for four. One is “pizza bianca”, two are “pizze bianche”.' }
      : { tiles: ['rosetta', 'quattro', 'Vorrei', 'rosette'], right: ['Vorrei|quattro|rosette'],
          hint: 'One each, so four. One is “rosetta”, four are “rosette”.' }) }),
  () => ({ picture: pizza ? 'bP2' : 'bR4', says: `${pizza ? 'Due pizze bianche' : 'Quattro rosette'}, subito! Altro?`,
    means: 'Right away! Anything else?',
    tiles: ['Quanto costa?', 'Vorrei', 'grazie', 'Basta così'],
    right: ['Basta così|grazie|Quanto costa?'],
    hint: 'Say that’s all, thank her, then ask the price.' }),
]

function playStep(index) {
  const step = steps[index]()
  showPicture(step.picture)
  $('progress').style.transform = `scaleX(${index / steps.length})`
  $('says').textContent = step.says
  $('means').textContent = step.means
  $('hint').textContent = ''
  frame.querySelectorAll('.spot').forEach((spot) => spot.remove())
  const next = () => (index + 1 < steps.length ? playStep(index + 1) : finish())
  const answer = $('answer')

  if (step.choose) {
    answer.replaceChildren()
    $('hint').textContent = 'Tap what you want on the counter.'
    const spot = (label, isPizza, box) => {
      const button = el('button', { type: 'button', className: 'spot' }, el('span', { textContent: label, lang: 'it' }))
      Object.assign(button.style, { left: `${box[0]}%`, top: `${box[1]}%`, width: `${box[2]}%`, height: `${box[3]}%` })
      button.onclick = () => { pizza = isPizza; next() }
      return button
    }
    frame.append(spot('le rosette', false, [2, 55, 38, 15]), spot('la pizza bianca', true, [67, 57, 30, 12]))
    return
  }

  const length = step.right[0].split('|').length
  const slot = el('div', { className: 'slot' })
  slot.setAttribute('role', 'group')
  slot.setAttribute('aria-label', 'Your sentence')
  let done = false
  const check = () => {
    if (slot.children.length < length) { $('hint').textContent = ''; return }
    const said = [...slot.children].map((tile) => tile.textContent).join('|')
    if (!step.right.includes(said)) {
      $('hint').textContent = `${step.hint} Tap a word to take it back.`
      return
    }
    done = true
    $('hint').textContent = ''
    slot.classList.add('right')
    setTimeout(next, 1100)
  }
  const tiles = el('div', { className: 'tiles' }, ...step.tiles.map((word) => {
    const tile = el('button', { type: 'button', className: 'tile', textContent: word, lang: 'it' })
    tile.onclick = () => {
      if (done || slot.children.length >= length) return
      const placed = el('button', { type: 'button', className: 'tile', textContent: word, lang: 'it' })
      placed.onclick = () => {
        if (done) return
        placed.remove()
        tile.classList.remove('used')
        tile.focus({ preventScroll: true })
        check()
      }
      tile.classList.add('used')
      slot.append(placed)
      check()
    }
    return tile
  }))
  answer.replaceChildren(slot, tiles)
}

function finish() {
  showPicture('bC')
  setTimeout(() => showPicture('bE'), 1400)
  $('progress').style.transform = 'scaleX(1)'
  $('says').textContent = 'Due euro. Ecco a Lei.'
  $('means').textContent = `Two euros, here you are. You came for bread and left with ${pizza ? 'two pizze bianche' : 'four rosette'}. Tomorrow she keeps a loaf for you.`
  $('how').hidden = true
  const joined = document.documentElement.classList.contains('joined')
  const again = el('button', { type: 'button', className: 'quiet', textContent: 'Play again' })
  again.onclick = () => { $('how').hidden = false; playStep(0) }
  const join = el('a', { className: 'go', href: '#top', textContent: 'Join the waitlist' })
  join.onclick = (event) => {
    event.preventDefault()
    $('email-top').scrollIntoView({ block: 'center' })
    $('email-top').focus({ preventScroll: true })
  }
  $('answer').replaceChildren(el('div', { className: 'after' }, ...(joined ? [] : [join]), again))
}
playStep(0)

/* ---------- the painting: tap a place, get the Italian ---------- */
const art = {
  luce: ['Guarda la luce!', 'Look at the light!', 'It comes in from the right, with the two men who have just walked in.'],
  mano: ['Guarda la mano!', 'Look at the hand!', 'It echoes Adam’s hand on Michelangelo’s ceiling, across the city in the Sistine Chapel.'],
  uomo: ['Guarda l’uomo!', 'Look at the man!', '“Who, me?” he seems to ask. People still argue about which man at the table is Matthew.'],
}
const dots = [...document.querySelectorAll('.dot')]
function showArt(word) {
  for (const dot of dots) dot.setAttribute('aria-pressed', String(dot.dataset.word === word))
  for (const [i, id] of ['art-says', 'art-means', 'art-note'].entries()) $(id).textContent = art[word][i]
}
for (const dot of dots) dot.onclick = () => showArt(dot.dataset.word)
showArt('luce')

/* ---------- the four cities ---------- */
const cities = {
  rome: { who: 'Paolo runs a bar in Rome. He’ll have your coffee ready.',
    stories: 'His city’s stories: Michelangelo’s ceiling, the film sets of Cinecittà, and who lived upstairs two thousand years ago.',
    scenes: [['courier', 'Check whose parcel it is'], ['barber', 'Book a haircut'], ['pharmacy', 'Get help for a headache']] },
  florence: { who: 'Giulia has a bookshop in Florence. She’ll find you the right page.',
    stories: 'Her city’s stories: Botticelli’s Primavera, Dante’s Italian, and the painter Artemisia Gentileschi.',
    scenes: [['fi_shoes', 'Return shoes that pinch'], ['fi_doctor', 'Explain how you feel'], ['fi_bike', 'Report a stolen bike']] },
  milan: { who: 'Matteo has a design studio in Milan. He’ll ask what you think.',
    stories: 'His city’s stories: a night at La Scala, Leonardo’s Last Supper, and the water under the streets.',
    scenes: [['mi_bank', 'Open an account'], ['mi_desk', 'Choose your workspace'], ['mi_repair', 'Explain what is broken']] },
  naples: { who: 'Enzo is a chef in Naples. He’ll put you to work.',
    stories: 'His city’s stories: a food counter in Pompeii, life beside Vesuvius, and the theatre of Eduardo De Filippo.',
    scenes: [['na_market', 'Bargain for a good price'], ['na_kitchen', 'Decide who does what'], ['na_wedding', 'Give a short speech']] },
}
const picks = [...document.querySelectorAll('[data-pick]')]
function showCity(name) {
  $('hosts').dataset.city = name
  for (const pick of picks) pick.setAttribute('aria-pressed', String(pick.dataset.pick === name))
  $('who').textContent = cities[name].who
  $('stories').textContent = cities[name].stories
  $('scenes').replaceChildren(...cities[name].scenes.map(([file, text]) =>
    el('li', {}, el('img', { src: `/img/${file}.webp`, alt: '', loading: 'lazy', width: 780, height: 1204 }), el('p', { textContent: text }))))
  $('scenes').scrollLeft = 0
}
for (const pick of picks) pick.onclick = () => showCity(pick.dataset.pick)
showCity('rome')
