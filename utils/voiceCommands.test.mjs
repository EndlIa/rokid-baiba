import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
const source = await readFile(new URL('./voiceCommands.js', import.meta.url), 'utf8')
const { parseVoiceCommand, createCommandRecognizer } = await import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'))
assert.equal(parseVoiceCommand('下一步。'), 'next')
assert.equal(parseVoiceCommand('上一步'), 'previous')
assert.equal(parseVoiceCommand('播报'), 'speak')
assert.equal(parseVoiceCommand('停止'), 'stop')
for (const phrase of ['下一步然后拍照', '拍照', '删除', '停止拍照', '']) assert.equal(parseVoiceCommand(phrase), '')
let instances = [], commands = [], statuses = []
class FakeRecognition {
  constructor() { instances.push(this) }
  start() { this.started = true }
  abort() { this.aborted = true }
}
const controller = createCommandRecognizer(FakeRecognition, text => statuses.push(text), cmd => commands.push(cmd))
controller.start()
let first = instances.at(-1)
assert.equal(first.started, true)
controller.start()
assert.equal(instances.length, 1)
controller.abort()
assert.equal(first.aborted, true)
first.onresult({ results: [[{ transcript: '下一步' }]] })
first.onerror({ error: 'not-allowed' })
first.onend()
assert.deepEqual(commands, [])
controller.start()
let second = instances.at(-1)
second.onresult({ results: [[{ transcript: '下一步' }]] })
second.onresult({ results: [[{ transcript: '下一步' }]] })
assert.deepEqual(commands, ['next'])
controller.start()
instances.at(-1).onerror({ error: 'not-allowed' })
assert.match(statuses.at(-1), /权限被拒/)
controller.start()
instances.at(-1).onresult({ results: [[{ transcript: '拍照' }]] })
assert.match(statuses.at(-1), /不支持/)
assert.deepEqual(commands, ['next'])
createCommandRecognizer(null, text => statuses.push(text), () => {}).start()
assert.match(statuses.at(-1), /不支持语音/)
console.log('voiceCommands tests passed')
