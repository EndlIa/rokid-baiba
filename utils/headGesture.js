// Page integrations may provide an always-enabled settings adapter; storage remains available for legacy callers.
export const HEAD_GESTURE_KEY = 'baibai.head-gesture.enabled.v1'
let sessionOverride = null

export function createHeadGestureSettings(storage) {
  let enabled = false
  let persistent = false
  try {
    enabled = storage.getStorageSync(HEAD_GESTURE_KEY) === true
    persistent = true
  } catch (error) {}
  if (sessionOverride !== null) { enabled = sessionOverride; persistent = false }
  function get() { return { enabled: enabled, persistent: persistent } }
  function set(value) {
    if (typeof value !== 'boolean') throw new TypeError('enabled must be a boolean')
    enabled = value
    try {
      storage.setStorageSync(HEAD_GESTURE_KEY, value)
      sessionOverride = null
      persistent = true
    } catch (error) { sessionOverride = value; persistent = false }
    return get()
  }
  return { get, set }
}

// Caller owns capability setup, phase gating and mapping accepted gestures to actions.
export function createHeadGestureController(settings, options = {}) {
  const now = options.now || Date.now
  const armMs = options.armMs === undefined ? 800 : options.armMs
  const cooldownMs = options.cooldownMs === undefined ? 1500 : options.cooldownMs
  const minConfidence = options.minConfidence === undefined ? 0.7 : options.minConfidence
  if (![armMs, cooldownMs, minConfidence].every(Number.isFinite) || armMs < 0 || cooldownMs < 0 ||
      minConfidence < 0 || minConfidence > 1 || typeof now !== 'function') {
    throw new TypeError('invalid head gesture options')
  }
  let visible = false
  let armedAt = 0
  let lastAction = null
  function show() { visible = true; armedAt = now() }
  function hide() { visible = false }
  function handle(event) {
    const time = now()
    if (!Number.isFinite(time) || !visible || !settings.get().enabled || time < armedAt || time - armedAt < armMs ||
        (lastAction !== null && (time < lastAction || time - lastAction < cooldownMs))) return null
    if (!event || (event.gesture !== 'nod' && event.gesture !== 'shake')) return null
    // Some implementations omit confidence; reject invalid or low values when supplied.
    if (event.confidence !== undefined &&
        (typeof event.confidence !== 'number' || !Number.isFinite(event.confidence) || event.confidence < minConfidence || event.confidence > 1)) return null
    lastAction = time
    return event.gesture
  }
  return { show, hide, handle }
}
