<script def>
{"navigationBarTitleText":"断舍离"}
</script>
<script setup>
import { createFeaturePage } from '../../utils/featurePage.js'
export default {
  ...createFeaturePage('declutter', ['整理桌面', '整理物品堆', '清理房间一角']),
  onPrimary() { this._primary() },
  onPrevious() { this._previous() },
  onNext() { this._next() },
  onGoalLeft() { this._move(-1) },
  onGoalRight() { this._move(1) },
  onChoose(event) { this._choose(event.currentTarget.dataset.value) },
  onEditReview() { this._editReview() },
  onRestart() { this._restart() },
  onBack() { this._back() }
}
</script>
<page>
  <view class="root">
    <view class="header"><text class="brand">摆摆  /  断舍离</text><text class="micro">MAKE ROOM FOR LIFE</text></view><view class="line"></view>
    <view class="stage" ink:if="{{phase === 'ready'}}"><view class="copy"><text class="overline">ITEM BY ITEM</text><text class="hero">给每件物品一个位置</text><text class="body">选择场景并拍照。摆摆逐件提问，你来决定保留、捐赠、回收或待定。</text><view class="selector"><text bindtap="onGoalLeft">‹</text><text class="goal">{{goal}}</text><text bindtap="onGoalRight">›</text></view></view><view class="stack"><view class="sheet sheet-back"></view><view class="sheet sheet-mid"></view><view class="sheet sheet-front"><text class="large">?</text><text class="micro">YOUR CHOICE</text></view></view></view>
    <view class="stage" ink:if="{{phase === 'capturing' || phase === 'analyzing'}}"><view class="copy"><text class="overline">ONE PHOTO</text><text class="hero">{{phase === 'capturing' ? '正在拍照' : '正在整理线索'}}</text><text class="body">仅分析本次照片，等待动效并非实时识别。</text></view><view class="stack"><view class="sheet sheet-back"></view><view class="sheet sheet-mid"></view><view class="sheet sheet-front"><text class="large">{{pulse + 1}}</text><text class="micro">PLEASE WAIT</text></view></view></view>
    <view class="stage result" ink:if="{{phase === 'result' || phase === 'review'}}"><view class="item-card"><text class="overline">{{phase === 'review' ? '选择清单' : '逐件判断'}}  {{index < total ? index + 1 : total}} / {{total}}</text><text class="hero">{{title}}</text><text class="body">{{detail}}</text><text class="small" ink:if="{{uncertainty}}">待确认：{{uncertainty}}</text><text class="small" ink:if="{{headFeedback}}">{{headFeedback}}</text></view><view class="decision"><text class="micro">{{phase === 'review' ? '本次选择' : '你的选择'}}</text><text class="decision-text">{{decisionText}}</text><text class="small">{{phase === 'review' ? (index === total ? '单击完成 · 向前滑动回顾' : '单击修改 · 滑动浏览') : '滑动切换 · 单击确认'}}</text></view></view>
    <view class="choices" ink:if="{{phase === 'result'}}"><view class="chip {{decision === 1 ? 'active' : ''}}" data-value="1" bindtap="onChoose"><text>保留</text></view><view class="chip {{decision === 2 ? 'active' : ''}}" data-value="2" bindtap="onChoose"><text>捐赠</text></view><view class="chip {{decision === 3 ? 'active' : ''}}" data-value="3" bindtap="onChoose"><text>回收</text></view><view class="chip {{decision === 4 ? 'active' : ''}}" data-value="4" bindtap="onChoose"><text>待定</text></view></view>
    <view class="stage" ink:if="{{phase === 'error' || phase === 'empty'}}"><view class="copy"><text class="overline">{{errorStage}}</text><text class="hero">{{phase === 'error' ? '分析未完成' : '暂未识别出物品'}}</text><text class="body">{{phase === 'error' ? errorMsg : uncertainty}}</text></view></view>
    <view class="line"></view><view class="actions"><view class="button minor" ink:if="{{phase === 'result' || phase === 'review'}}" bindtap="onPrevious"><text>上一件</text></view><view class="button" bindtap="onPrimary"><text>{{phase === 'ready' ? '确认拍照' : phase === 'error' ? '重试拍照' : phase === 'empty' ? '重新选择' : phase === 'result' ? '确认 · 下一件' : phase === 'review' ? (index === total ? '完成' : '修改这件') : '请稍候'}}</text></view><view class="button minor" ink:if="{{phase === 'review'}}" bindtap="onNext"><text>下一件</text></view><view class="button minor" ink:if="{{phase === 'review'}}" bindtap="onEditReview"><text>修改</text></view></view><text class="hint">选择仅保留本次页面 · 不自动处置任何物品</text>
  </view>
</page>
<style>
.root { width:480px; height:352px; background-color:#000; padding:12px 16px; box-sizing:border-box; display:flex; flex-direction:column; }.header { height:26px; display:flex; flex-direction:row; justify-content:space-between; align-items:center; }.brand { font-size:14px; color:#40ff5e; }.micro,.overline { font-size:10px; color:rgba(64,255,94,0.55); }.line { height:1px; background-color:rgba(64,255,94,0.25); }
.stage { flex:1 1 auto; min-height:0; display:flex; flex-direction:row; align-items:center; }.copy { flex:1 1 0; display:flex; flex-direction:column; padding-right:12px; }.hero { font-size:21px; color:#40ff5e; margin:7px 0; }.body { font-size:13px; line-height:19px; color:rgba(64,255,94,0.8); }.small { font-size:10px; line-height:14px; color:rgba(64,255,94,0.55); margin-top:5px; }.selector { margin-top:12px; display:flex; flex-direction:row; justify-content:space-around; border:1px solid rgba(64,255,94,0.6); padding:5px; color:#40ff5e; }.goal { font-size:14px; color:#40ff5e; }
.stack { position:relative; width:150px; height:150px; display:flex; align-items:center; justify-content:center; }.sheet { position:absolute; width:110px; height:126px; border:1px solid rgba(64,255,94,0.55); background-color:#001508; }.sheet-back { transform:rotate(-12deg) translate(-12px,0); }.sheet-mid { transform:rotate(10deg) translate(10px,0); }.sheet-front { display:flex; flex-direction:column; align-items:center; justify-content:center; animation:float 2.2s ease-in-out infinite; }.large { font-size:56px; color:#40ff5e; }.item-card { flex:1 1 0; display:flex; flex-direction:column; border-left:3px solid #40ff5e; padding:8px 12px; animation:enter 400ms ease-out; }.decision { width:110px; height:100px; display:flex; flex-direction:column; justify-content:center; align-items:center; border:1px solid rgba(64,255,94,0.45); }.decision-text { font-size:23px; color:#40ff5e; margin:8px 0; }.choices { height:36px; display:flex; flex-direction:row; gap:5px; }.chip { flex:1 1 0; border:1px solid rgba(64,255,94,0.35); display:flex; justify-content:center; align-items:center; color:#40ff5e; font-size:11px; }.active { background-color:rgba(64,255,94,0.22); border-color:#40ff5e; }
.actions { height:42px; display:flex; flex-direction:row; gap:8px; align-items:center; }.button { flex:1 1 0; height:30px; border:1px solid #40ff5e; display:flex; align-items:center; justify-content:center; color:#40ff5e; font-size:12px; }.minor { flex:0 0 62px; border-color:rgba(64,255,94,0.4); }.hint { height:18px; font-size:10px; color:rgba(64,255,94,0.48); }
@keyframes float { from { transform:translate(0,0); } 50% { transform:translate(0,-7px); } to { transform:translate(0,0); } } @keyframes enter { from { opacity:0; transform:translate(-14px,0); } to { opacity:1; transform:translate(0,0); } }
</style>
