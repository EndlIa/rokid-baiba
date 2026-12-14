import { raceTimeout } from './async.js'

const RULES = {
  ergonomics: '人体工学：结合用户选择的使用场景，仅根据照片可见的桌椅设备提出调整建议。不清楚姿势、光照、距离时说明需用户确认；不诊断，不声称测量高度、距离、角度。',
  declutter: '断舍离：仅列出照片中可见、可辨认的物品，为每件物品提出一句帮助用户判断的问题。无法辨认则说明，不得捏造物品，不代替用户决定去留。',
  room: '房间布局：仅依据照片可见内容提出最多两个不同概念方案，不假设画外门窗、通道、尺寸、承重。每个方案列出2至4个照片里可辨认的家具或功能区域，每个节点坐标表示建议的示意关系，而不是照片测量结果。若不能辨认出足够物品，不要编造，返回空方案并说明。'
}
const fail = (stage, message) => { const error = new Error(message); error.stage = stage; return error }
const text = (s, max) => typeof s === 'string' && !!s.trim() && s.trim().length <= max
export function parseFeatureResult(raw) {
  if (typeof raw !== 'string') return null
  const clean = raw.trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/, '')
  try { return JSON.parse(clean) } catch (e) { return null }
}
export function validateFeatureResult(value, mode) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return { ok: false, error: '结果不是对象' }
  if (!Array.isArray(value.uncertainties) || value.uncertainties.length > 5 || !value.uncertainties.every(s => text(s, 80))) return { ok: false, error: '不确定项格式有误' }
  const uncertainties = value.uncertainties.map(s => s.trim())
  if (mode === 'room') {
    if (!Array.isArray(value.plans) || value.plans.length > 2) return { ok: false, error: '布局方案格式有误' }
    const plans = []
    for (const plan of value.plans) {
      if (!plan || !text(plan.title, 16) || !text(plan.detail, 80) || !Array.isArray(plan.nodes) || plan.nodes.length < 2 || plan.nodes.length > 4) return { ok: false, error: '布局方案内容有误' }
      const nodes = []
      for (const n of plan.nodes) {
        if (!n || !text(n.label, 8) || !Number.isFinite(n.x) || !Number.isFinite(n.y) || n.x < 0 || n.x > 100 || n.y < 0 || n.y > 100) return { ok: false, error: '布局示意节点有误' }
        nodes.push({ label: n.label.trim(), x: n.x, y: n.y })
      }
      if (new Set(nodes.map(node => node.label)).size !== nodes.length) return { ok: false, error: '同一方案中物品名称重复' }
      plans.push({ title: plan.title.trim(), detail: plan.detail.trim(), nodes })
    }
    if (!plans.length && !uncertainties.length) return { ok: false, error: '未给出方案或无法判断的原因' }
    return { ok: true, result: { plans, uncertainties } }
  }
  if (!Array.isArray(value.items) || value.items.length > 5) return { ok: false, error: '结果列表格式有误' }
  const items = []
  for (const item of value.items) {
    if (!item || !text(item.title, 18) || !text(item.detail, 80)) return { ok: false, error: '项目内容无效或过长' }
    items.push({ title: item.title.trim(), detail: item.detail.trim() })
  }
  if (!items.length && !uncertainties.length) return { ok: false, error: '未给出结果或无法判断的原因' }
  return { ok: true, result: { items, uncertainties } }
}
export async function analyzeFeature(options) {
  const mode = options && options.mode
  if (!RULES[mode]) throw fail('准备分析', '未知功能')
  if (!options.dataUrl) throw fail('准备分析', '没有照片')
  if (typeof LanguageModel === 'undefined') throw fail('检查模型', '当前环境不支持语言模型')
  const report = typeof options.onStage === 'function' ? options.onStage : function () {}
  report('检查模型')
  if (await raceTimeout(LanguageModel.availability(), 8000, '检查模型') !== 'available') throw fail('检查模型', '语言模型不可用')
  report('初始化模型')
  let expired = false
  const pending = LanguageModel.create({ initialPrompts: [{ role: 'system', content: '你是空间整理助手。只依据清晰可见信息，不清楚就写 uncertainties，不编造。' + RULES[mode] + '只输出 JSON。' }] })
  pending.then(session => { if (expired && session) { try { session.destroy() } catch (e) {} } }, () => {})
  let session
  try { session = await raceTimeout(pending, 10000, '初始化模型') } catch (e) { expired = true; throw e }
  let raw
  try {
    report('分析照片')
    const schema = mode === 'room'
      ? '{"plans":[{"title":"方案名称不超过16字","detail":"方案说明不超过80字","nodes":[{"label":"物品名不超过8字","x":20,"y":30},{"label":"物品名","x":70,"y":60}]}],"uncertainties":["无法判断之处"]}。x、y 为0到100的概念相对位置，不是测量。无法辨认物品时 plans 为空数组。'
      : '{"items":[{"title":"标题不超过18字","detail":"建议或问题不超过80字"}],"uncertainties":["无法判断之处"]}。无法辨认时 items 为空数组。'
    raw = await raceTimeout(session.prompt([{ role: 'user', content: [
      { type: 'text', text: '用户选择的需求：' + (options.goal || '综合建议') + '。请按如下结构输出：' + schema },
      { type: 'image_url', image_url: { url: options.dataUrl } }
    ] }]), 40000, '分析照片')
  } finally { try { session.destroy() } catch (e) {} }
  report('解析结果')
  const checked = validateFeatureResult(parseFeatureResult(raw), mode)
  if (!checked.ok) throw fail('解析结果', checked.error)
  return checked.result
}
