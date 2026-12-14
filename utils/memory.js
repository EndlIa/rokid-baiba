// 只保存用户确认的文字；不接收照片或模型结果。
export const MEMORY_KEY = 'baibai.item-memory.v1'

export function cleanText(value, limit) {
  return typeof value === 'string' ? value.trim().slice(0, limit) : ''
}

export function readMemories(storage) {
  let value
  try { value = storage.getStorageSync(MEMORY_KEY) } catch (error) {
    throw new Error('读取失败，请检查本地存储后重试')
  }
  if (value === undefined) return []
  if (!value || value.version !== 1 || !Array.isArray(value.items) || value.items.some(item =>
    !item || typeof item.id !== 'string' || !item.id || typeof item.name !== 'string' || !item.name.trim() ||
    typeof item.location !== 'string' || !item.location.trim() || typeof item.updatedAt !== 'number' || !Number.isFinite(item.updatedAt)
  ) || new Set(value.items.map(item => item.id)).size !== value.items.length) {
    throw new Error('记录格式异常，已停止写入以免覆盖原数据')
  }
  return value.items.map(item => ({ id: item.id, name: item.name, location: item.location, updatedAt: item.updatedAt }))
}

export function writeMemories(storage, items) {
  try { storage.setStorageSync(MEMORY_KEY, { version: 1, items: items }) } catch (error) {
    throw new Error('保存失败，结果未确认；请检查存储空间并重新读取')
  }
}

export function matchingMemories(items, query) {
  const needle = cleanText(query, 80).toLowerCase()
  return needle ? items.filter(item => (item.name + ' ' + item.location).toLowerCase().indexOf(needle) !== -1) : items
}

export function upsertMemory(items, id, name, location, now) {
  name = cleanText(name, 40)
  location = cleanText(location, 100)
  if (!name || !location) throw new Error('请填写物品名称和具体位置')
  if (id && !items.some(item => item.id === id)) throw new Error('这条记录已不存在，请返回重试')
  const stamp = typeof now === 'number' ? now : Date.now()
  const newId = id || String(stamp) + '-' + Math.random().toString(36).slice(2)
  const record = { id: newId, name: name, location: location, updatedAt: stamp }
  return [record].concat(items.filter(item => item.id !== newId))
}
