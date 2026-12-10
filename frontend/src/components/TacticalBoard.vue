<template>
  <div class="tactical-board-container" :style="containerStyle">
    <iframe
      ref="boardIframe"
      :src="iframeSrc"
      class="board-iframe"
      frameborder="0"
      allowfullscreen
      style="width:100%;height:100%;border:none;display:block"
    ></iframe>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, onUnmounted, watch, nextTick } from 'vue'

const props = defineProps({
  elements: {
    type: Array,
    default: () => []
  },
  fieldMode: {
    type: String,
    default: 'full'
  }
})

const emit = defineEmits(['update:elements', 'update:fieldMode', 'update:nonRiconosciuti'])

const boardIframe = ref(null)
const iframeSrc = ref('/lavagna-20250702.html')
const boardHeight = ref(0)
const boardWidth = ref(0)
const containerStyle = computed(() => ({
  height: boardHeight.value > 0 ? boardHeight.value + 'px' : '60vh'
}))
const lastSentElements = ref(null)
const lastCanvasTs = ref(0)
const isProcessingUpdate = ref(false)
const isRequesting = ref(false)
let elementsResolve = null
let elementsTimeout = null
let unloadHandler = null

const safeTargetOrigin = () =>
  window.location.origin && window.location.origin !== 'null' ? window.location.origin : '*'

const isTrustedOrigin = (origin) => {
  const own = window.location.origin
  return !own || own === 'null' || origin === own
}

onMounted(() => {
  const params = new URLSearchParams()
  params.set('fieldMode', props.fieldMode || 'full')
  iframeSrc.value = `/lavagna-20250702.html?${params.toString()}`

  nextTick(() => {
    if (boardIframe.value) {
      unloadHandler = () => {
        window.addEventListener('message', handleMessage)
        // Chiedi all'iframe l'altezza ideale per il campo a piena larghezza
        try {
          boardIframe.value.contentWindow.postMessage({type:'requestSize'}, safeTargetOrigin())
        } catch(e) {}
        // Invia elementi via postMessage dopo il load
        const hasElements = props.elements && props.elements.length > 0
        if (hasElements) {
          lastSentElements.value = JSON.stringify(props.elements)
          try {
            const clonedElements = JSON.parse(JSON.stringify(props.elements))
            boardIframe.value.contentWindow.postMessage({type:'loadElements', elements: clonedElements}, safeTargetOrigin())
          } catch(e) {
            console.error('[TacticalBoard] Errore invio elementi iniziali:', e)
          }
        }
      }
      boardIframe.value.addEventListener('load', unloadHandler)
    }
  })
})

onUnmounted(() => {
  if (boardIframe.value && unloadHandler) {
    boardIframe.value.removeEventListener('load', unloadHandler)
  }
  window.removeEventListener('message', handleMessage)
  if (elementsTimeout) clearTimeout(elementsTimeout)
})

function handleMessage(event) {
  if (!boardIframe.value || event.source !== boardIframe.value.contentWindow) return
  if (!isTrustedOrigin(event.origin)) return

  if (event.data && event.data.type === 'requestHeight') {
    const h = Math.round(event.data.height || 0)
    if (h > 0) boardHeight.value = Math.max(240, h)
    const w = Math.round(event.data.width || 0)
    if (w > 0) boardWidth.value = w
    return
  }

  if (event.data && event.data.type === 'fieldModeChanged') {
    emit('update:fieldMode', event.data.mode)
    return
  }

  if (event.data && event.data.type === 'elementsUpdated') {
    if (isRequesting.value) return
    const elementsStr = JSON.stringify(event.data.elements)
    if (elementsStr !== lastSentElements.value) {
      isProcessingUpdate.value = true
      lastSentElements.value = elementsStr
      lastCanvasTs.value = event.data.canvasTs || 0
      // cosa NON sappiamo dipingere lo sa solo la lavagna: la pagina non si tiene una sua lista di
      // tipi, che e' il modo in cui due elenchi divergono il giorno che si aggiunge uno strumento
      emit('update:nonRiconosciuti', Array.isArray(event.data.nonRiconosciuti) ? event.data.nonRiconosciuti : [])
      emit('update:elements', event.data.elements)

      nextTick(() => {
        isProcessingUpdate.value = false
      })
    }
  }
}

watch(() => props.elements, (newElements) => {
  if (isProcessingUpdate.value) return
  if (!newElements || newElements.length === 0) return

  const newStr = JSON.stringify(newElements)
  if (newStr === lastSentElements.value) return

  lastSentElements.value = newStr
  const iframeWindow = boardIframe.value?.contentWindow
  if (!iframeWindow) return

  try {
    const clonedElements = JSON.parse(JSON.stringify(newElements))
    iframeWindow.postMessage({type:'loadElements', elements: clonedElements, canvasTs: lastCanvasTs.value}, safeTargetOrigin())
  } catch(e) {
    console.error('[TacticalBoard] Errore invio elementi all\'iframe:', e)
  }
}, { deep: true })

watch(() => props.fieldMode, (newMode) => {
  const iframeWindow = boardIframe.value?.contentWindow
  if (iframeWindow) {
    try {
      iframeWindow.postMessage({type:'updateFieldMode', mode: newMode}, safeTargetOrigin())
    } catch(e) {
      console.error('[TacticalBoard] Errore invio fieldMode:', e)
    }
  }
})

function requestElements() {
  const iframeWindow = boardIframe.value?.contentWindow
  if (!iframeWindow) return Promise.resolve(null)

  return new Promise((resolve) => {
    isRequesting.value = true
    elementsTimeout = setTimeout(() => {
      isRequesting.value = false
      resolve(null)
    }, 2000)

    const handler = (event) => {
      if (event.source === iframeWindow && isTrustedOrigin(event.origin) && event.data && event.data.type === 'elementsUpdated') {
        clearTimeout(elementsTimeout)
        isRequesting.value = false
        window.removeEventListener('message', handler)
        resolve(event.data.elements)
      }
    }

    window.addEventListener('message', handler)
    iframeWindow.postMessage({type:'getElements'}, safeTargetOrigin())
  })
}

defineExpose({ requestElements, boardWidth })
</script>

<style scoped>
.tactical-board-container {
  width: 100%;
  height: 100%;
  overflow: hidden;
}

.board-iframe {
  width: 100%;
  height: 100%;
  border: none;
  display: block;
}
</style>