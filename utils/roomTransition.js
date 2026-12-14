// Only matched, uniquely named model nodes move. Nodes in one plan fade in or out.
export function roomFrame(from, to, progress) {
  const t = Math.max(0, Math.min(1, progress))
  const oldNodes = Array.isArray(from) ? from : []
  const newNodes = Array.isArray(to) ? to : []
  const frame = []
  for (const n of newNodes) {
    const prior = oldNodes.find(item => item.label === n.label)
    frame.push({ label: n.label, x: prior ? prior.x + (n.x - prior.x) * t : n.x, y: prior ? prior.y + (n.y - prior.y) * t : n.y, alpha: prior ? 1 : t })
  }
  for (const n of oldNodes) if (!newNodes.some(item => item.label === n.label)) frame.push({ label: n.label, x: n.x, y: n.y, alpha: 1 - t })
  return frame
}
