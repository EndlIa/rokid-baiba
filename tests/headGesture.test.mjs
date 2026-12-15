import assert from 'node:assert/strict'
import { HEAD_GESTURE_KEY, createHeadGestureSettings, createHeadGestureController } from '../utils/headGesture.js'

let stored
let failRead = false
let failWrite = false
const storage = {
  getStorageSync(key) { assert.equal(key, HEAD_GESTURE_KEY); if (failRead) throw Error('read'); return stored },
  setStorageSync(key, value) { assert.equal(key, HEAD_GESTURE_KEY); if (failWrite) throw Error('write'); stored = value }
}
let settings = createHeadGestureSettings(storage)
assert.deepEqual(settings.get(), { enabled: false, persistent: true })
assert.deepEqual(settings.set(true), { enabled: true, persistent: true })
assert.equal(createHeadGestureSettings(storage).get().enabled, true)
assert.throws(() => settings.set('false'), TypeError)
failWrite = true
assert.deepEqual(settings.set(false), { enabled: false, persistent: false })
assert.equal(settings.get().enabled, false)
assert.equal(createHeadGestureSettings(storage).get().enabled, false)
failWrite = false
assert.deepEqual(settings.set(false), { enabled: false, persistent: true })
failRead = true
settings = createHeadGestureSettings(storage)
assert.deepEqual(settings.get(), { enabled: false, persistent: false })
failRead = false
stored = 'true'
assert.equal(createHeadGestureSettings(storage).get().enabled, false)

let t = 0
settings.set(true)
const controller = createHeadGestureController(settings, { now: () => t })
const event = gesture => ({ gesture })
assert.equal(controller.handle(event('nod')), null)
controller.show()
t = 799; assert.equal(controller.handle(event('nod')), null)
t = 800; assert.equal(controller.handle(event('nod')), 'nod') // missing confidence accepted
t = 1100; assert.equal(controller.handle(event('shake')), null) // shared cooldown
t = 2300; assert.equal(controller.handle({ gesture: 'shake', confidence: 0.7 }), 'shake')
t = 3800; assert.equal(controller.handle({ gesture: 'nod', confidence: 0.69 }), null)
assert.equal(controller.handle({ gesture: 'nod', confidence: null }), null)
assert.equal(controller.handle({ gesture: 'nod', confidence: NaN }), null)
assert.equal(controller.handle(event('other')), null)
assert.equal(controller.handle(null), null)
assert.equal(controller.handle(event('nod')), 'nod')
controller.hide()
t = 5300; assert.equal(controller.handle(event('nod')), null)
controller.show()
t = 6099; assert.equal(controller.handle(event('shake')), null)
t = 6100; assert.equal(controller.handle(event('shake')), 'shake')
settings.set(false)
t = 7600; assert.equal(controller.handle(event('nod')), null)
settings.set(true)
assert.equal(controller.handle(event('nod')), 'nod')
assert.throws(() => createHeadGestureController(settings, { cooldownMs: -1 }), TypeError)
console.log('head gesture settings, lifecycle, validation and cooldown checks passed')
