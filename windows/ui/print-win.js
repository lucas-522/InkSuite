'use strict'
window.chrome.webview.addEventListener('message', async event => {
  document.title = String(event.data.doc?.meta?.title || '数学作业').slice(0,90)
  const result = await paginate(event.data.doc)
  window.chrome.webview.postMessage(result)
}, {once:true})
