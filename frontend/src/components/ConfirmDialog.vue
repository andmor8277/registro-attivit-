<template>
  <Teleport to="body">
    <Transition name="conferma">
      <div v-if="stato" class="conferma-backdrop" @click.self="rispondiConferma(false)">
        <div
          class="conferma-card"
          role="alertdialog"
          aria-modal="true"
          :aria-label="stato.titolo"
        >
          <div class="conferma-icona" :class="{ 'conferma-icona--pericolo': stato.pericoloso }">
            <svg v-if="stato.pericoloso" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <path d="M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z"/>
              <line x1="12" y1="9" x2="12" y2="13"/>
              <line x1="12" y1="17" x2="12.01" y2="17"/>
            </svg>
            <svg v-else viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <circle cx="12" cy="12" r="10"/>
              <path d="M9.09 9a3 3 0 015.83 1c0 2-3 3-3 3"/>
              <line x1="12" y1="17" x2="12.01" y2="17"/>
            </svg>
          </div>
          <h3 class="conferma-titolo">{{ stato.titolo }}</h3>
          <p v-if="stato.messaggio" class="conferma-messaggio">{{ stato.messaggio }}</p>
          <div class="conferma-azioni">
            <button type="button" class="conferma-btn conferma-btn--annulla" @click="rispondiConferma(false)">
              {{ stato.annullaLabel }}
            </button>
            <button
              type="button"
              ref="bottoneConferma"
              class="conferma-btn"
              :class="stato.pericoloso ? 'conferma-btn--pericolo' : 'conferma-btn--primario'"
              @click="rispondiConferma(true)"
            >
              {{ stato.confermaLabel }}
            </button>
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>

<script setup>
import { ref, watch, nextTick, onBeforeUnmount } from 'vue'
import { usaStatoConferma, rispondiConferma } from '../composables/useConfirm.js'

const stato = usaStatoConferma()
const bottoneConferma = ref(null)
let elementoPrecedente = null

function gestisciTasto(e) {
  if (!stato.value) return
  if (e.key === 'Escape') {
    e.preventDefault()
    rispondiConferma(false)
  }
}

watch(stato, async (nuovo) => {
  if (nuovo) {
    elementoPrecedente = document.activeElement
    document.addEventListener('keydown', gestisciTasto)
    document.body.style.overflow = 'hidden'
    await nextTick()
    bottoneConferma.value?.focus()
  } else {
    document.removeEventListener('keydown', gestisciTasto)
    document.body.style.overflow = ''
    if (elementoPrecedente && typeof elementoPrecedente.focus === 'function') {
      elementoPrecedente.focus()
    }
    elementoPrecedente = null
  }
})

onBeforeUnmount(() => {
  document.removeEventListener('keydown', gestisciTasto)
  document.body.style.overflow = ''
})
</script>

<style scoped>
.conferma-backdrop {
  position: fixed;
  inset: 0;
  background: rgba(22, 24, 29, 0.45);
  backdrop-filter: blur(4px);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 9000;
  padding: 1rem;
}

.conferma-card {
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg, 14px);
  padding: 1.5rem;
  width: 100%;
  max-width: 400px;
  box-shadow: 0 20px 60px rgba(22, 24, 29, 0.25);
  text-align: center;
}

.conferma-icona {
  width: 48px;
  height: 48px;
  margin: 0 auto 0.9rem;
  border-radius: 50%;
  display: flex;
  align-items: center;
  justify-content: center;
  background: var(--color-info-soft, #eaf1fe);
  color: var(--color-info);
}

.conferma-icona--pericolo {
  background: rgba(220, 38, 38, 0.1);
  color: var(--color-error);
}

.conferma-icona svg {
  width: 24px;
  height: 24px;
}

.conferma-titolo {
  font-size: 1.1rem;
  font-weight: 700;
  color: var(--color-text);
  margin-bottom: 0.4rem;
}

.conferma-messaggio {
  font-size: 0.9rem;
  color: var(--color-text-secondary);
  line-height: 1.5;
  white-space: pre-line;
  overflow-wrap: anywhere;
  margin-bottom: 1.25rem;
}

.conferma-azioni {
  display: flex;
  gap: 0.75rem;
}

.conferma-btn {
  flex: 1;
  padding: 0.7rem 1rem;
  border-radius: var(--radius-md, 10px);
  font-size: 0.925rem;
  font-weight: 600;
  font-family: inherit;
  cursor: pointer;
  border: none;
  transition: all 0.15s;
  min-height: 44px;
}

.conferma-btn--annulla {
  background: var(--color-bg);
  border: 1px solid var(--color-border);
  color: var(--color-text-secondary);
}

.conferma-btn--annulla:hover {
  background: var(--color-border-light);
  color: var(--color-text);
}

.conferma-btn--primario {
  background: linear-gradient(135deg, var(--color-primary), var(--color-primary-dark));
  color: #fff;
}

.conferma-btn--primario:hover:not(:disabled) {
  box-shadow: 0 6px 18px rgba(220, 38, 38, 0.35);
  transform: translateY(-1px);
}

.conferma-btn--pericolo {
  background: var(--color-error);
  color: #fff;
}

.conferma-btn--pericolo:hover:not(:disabled) {
  background: var(--color-primary-dark, #b91c1c);
  box-shadow: 0 6px 18px rgba(220, 38, 38, 0.35);
  transform: translateY(-1px);
}

.conferma-btn:focus-visible {
  outline: 2px solid var(--color-primary);
  outline-offset: 2px;
}

.conferma-enter-active, .conferma-leave-active { transition: opacity 0.18s ease; }
.conferma-enter-active .conferma-card, .conferma-leave-active .conferma-card { transition: transform 0.18s ease; }
.conferma-enter-from, .conferma-leave-to { opacity: 0; }
.conferma-enter-from .conferma-card { transform: scale(0.95) translateY(8px); }
.conferma-leave-to .conferma-card { transform: scale(0.97); }

@media (max-width: 480px) {
  .conferma-backdrop { align-items: flex-end; padding: 0; }
  .conferma-card {
    max-width: 100%;
    border-radius: var(--radius-lg, 14px) var(--radius-lg, 14px) 0 0;
    padding: 1.25rem;
  }
  .conferma-azioni { flex-direction: column-reverse; }
}
</style>
