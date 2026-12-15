import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'

const pageUrl = new URL('../pages/organize/organize.ink', import.meta.url)
const source = await readFile(pageUrl, 'utf8')
let setup = source.match(/<script setup>([\s\S]*?)<\/script>/)[1]
setup = setup.replace("import wx from 'wx'", 'const wx = globalThis.__mockWx')
setup = setup.replace(/from '((?:\.\.\/)+utils\/[^']+)'/g, (_, path) => `from '${new URL(path, pageUrl).href}'`)
globalThis.__mockWx = { createCanvasContext: () => null }
const { default: definition } = await import('data:text/javascript;base64,' + Buffer.from(setup).toString('base64'))
function createPage() {
  const page = { ...definition, data: structuredClone(definition.data) }
  page.setData = function (patch, callback) {
    if (arguments.length > 1 && typeof callback !== 'function') throw new TypeError('callback must be a function when supplied')
    Object.assign(this.data, patch)
    if (callback) callback()
  }
  page.onLoad({})
  page._armedAt = Date.now() - 1000
  return page
}
for (let i = 0; i < 3; i++) {
  const page = createPage()
  page.onTapGoal({ currentTarget: { dataset: { idx: i } } })
  assert.equal(page.data.goalIdx, i)
  assert.equal(page.data.phase, 'ready')
  page.onUnload()
}
const targetOnly = createPage()
targetOnly.onTapGoal({ target: { dataset: { idx: 2 } } })
assert.equal(targetOnly.data.goalIdx, 2)
assert.equal(targetOnly.data.phase, 'ready')
targetOnly.onUnload()
const click = createPage()
click.onTapPrimary()
assert.equal(click.data.phase, 'ready')
click.onUnload()
const key = createPage()
let prevented = false
key.onKeyUp({ code: 'Enter', preventDefault() { prevented = true } })
assert.equal(key.data.phase, 'ready')
assert.equal(prevented, true)
key.onUnload()
console.log('organize goal taps, button and Enter transition passed')
