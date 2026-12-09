<template>
  <Teleport to="body">
    <div class="toast-host" aria-live="polite">
      <TransitionGroup name="toast">
        <div
          v-for="t in toasts"
          :key="t.id"
          class="toast"
          :class="'toast--' + t.tipo"
          :role="t.tipo === 'error' ? 'alert' : 'status'"
        >
          <span class="toast-icono" v-html="icone[t.tipo]"></span>
          <span class="toast-testo">{{ t.messaggio }}</span>
          <button type="button" class="toast-chiudi" aria-label="Chiudi notifica" @click="rimuoviToast(t.id)">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <line x1="18" y1="6" x2="6" y2="18"/>
              <line x1="6" y1="6" x2="18" y2="18"/>
            </svg>
          </button>
        </div>
      </TransitionGroup>
    </div>
  </Teleport>
</template>

<script setup>
import { useToasts, rimuoviToast } from '../composables/useToast.js'

const toasts = useToasts()

const icone = {
  success: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><path d="M20 6L9 17l-5-5"/></svg>',
  error: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>',
  info: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><circle cx="12" cy="12" r="10"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>',
  warning: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><path d="M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
}
</script>

<style scoped>
.toast-host {
  position: fixed;
  top: 1rem;
  right: 1rem;
  z-index: 10000;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  width: min(380px, calc(100vw - 2rem));
  pointer-events: none;
}

.toast {
  pointer-events: auto;
  display: flex;
  align-items: flex-start;
  gap: 0.6rem;
  padding: 0.75rem 0.85rem;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-left-width: 3px;
  border-radius: var(--radius-md, 10px);
  box-shadow: 0 8px 28px rgba(22, 24, 29, 0.16);
  font-size: 0.9rem;
  line-height: 1.4;
  color: var(--color-text);
}

.toast--success { border-left-color: var(--color-success); }
.toast--error { border-left-color: var(--color-error); }
.toast--info { border-left-color: var(--color-info); }
.toast--warning { border-left-color: var(--color-accent); }

.toast-icono {
  flex-shrink: 0;
  width: 19px;
  height: 19px;
  margin-top: 1px;
  display: flex;
}

.toast-icono :deep(svg) {
  width: 19px;
  height: 19px;
}

.toast--success .toast-icono { color: var(--color-success); }
.toast--error .toast-icono { color: var(--color-error); }
.toast--info .toast-icono { color: var(--color-info); }
.toast--warning .toast-icono { color: var(--color-accent); }

.toast-testo {
  flex: 1;
  min-width: 0;
  overflow-wrap: anywhere;
  white-space: pre-line;
}

.toast-chiudi {
  flex-shrink: 0;
  background: none;
  border: none;
  padding: 2px;
  cursor: pointer;
  color: var(--color-text-muted);
  transition: color 0.15s;
}

.toast-chiudi:hover { color: var(--color-text); }

.toast-chiudi svg {
  width: 15px;
  height: 15px;
  display: block;
}

/* Entrata/uscita: da destra su desktop, dall'alto su telefono */
.toast-enter-active, .toast-leave-active { transition: all 0.25s ease; }
.toast-enter-from { opacity: 0; transform: translateX(24px); }
.toast-leave-to { opacity: 0; transform: translateY(-8px); }
.toast-move { transition: transform 0.25s ease; }

@media (max-width: 640px) {
  .toast-host {
    top: 0.75rem;
    right: 0.75rem;
    left: 0.75rem;
    width: auto;
  }
  .toast-enter-from { opacity: 0; transform: translateY(-16px); }
}
</style>
