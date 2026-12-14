import assert from 'node:assert/strict'
import { createVoiceController } from '../utils/voice.js'

const states = []
const voice = createVoiceController(value => states.push(value))
await voice.speak('测试')
assert.match(states.pop(), /不支持/)
let aborted = 0
let destroyed = 0
let stopped = 0
let played = 0
let resolveTask
const makeTask = () => ({ abort() { aborted++ }, finished: Promise.resolve() })
globalThis.SpeechSynthesisUtterance = class { constructor(text) { this.text = text } }
globalThis.SpeechAudioPlayer = class {
  play() { played++ }
  stop() { stopped++ }
  destroy() { destroyed++ }
}
globalThis.speechSynthesis = { synthesize() { return new Promise(resolve => { resolveTask = resolve }) } }
const pending = voice.speak('测试')
voice.stop()
resolveTask(makeTask())
await pending
assert.equal(aborted, 1)
assert.equal(played, 0)
const active = voice.speak('测试')
resolveTask(makeTask())
await active
assert.equal(played, 1)
voice.stop()
assert.equal(stopped, 1)
assert.equal(destroyed, 1)
assert.equal(aborted, 2)
globalThis.speechSynthesis.synthesize = async () => { throw Error('offline') }
await voice.speak('测试')
assert.match(states.pop(), /失败/)
await voice.speak(' ')
assert.match(states.pop(), /没有/)
console.log('voice capability, cancellation, cleanup and failure checks passed')
