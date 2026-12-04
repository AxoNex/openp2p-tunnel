<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import { computed, onMounted, ref } from "vue";
import { useI18n } from "vue-i18n";
import { api } from "../../../lib/api";
import { uiStore } from "../../../lib/stores/uiStore";
import { ICONS } from "../icons";
import type { AppConfig, UiStyle, UpdateResult } from "../../../lib/types";

const { t } = useI18n();

const config = ref<AppConfig | null>(null);
const saving = ref(false);

const currentVersion = ref("");
const updateResult = ref<UpdateResult | null>(null);
const updating = ref(false);
const updateStage = ref<"" | "checking" | "downloading" | "restarting">("");

const stageLabel = computed(() => {
  switch (updateStage.value) {
    case "checking":
      return t("config.checking");
    case "downloading":
      return t("config.downloading");
    case "restarting":
      return t("config.restarting");
    default:
      return t("config.updating");
  }
});

const langCode = ref(uiStore.lang);
const styleCode = ref<UiStyle>(uiStore.uiStyle);
const monet = ref(uiStore.monetEnabled);

const token = computed({
  get: () => config.value?.network.Token ?? "",
  set: (v: string) => {
    if (config.value) config.value.network.Token = v;
  },
});
const node = computed({
  get: () => config.value?.network.Node ?? "",
  set: (v: string) => {
    if (config.value) config.value.network.Node = v;
  },
});
const serverHost = computed({
  get: () => config.value?.network.ServerHost ?? "api.openp2p.cn",
  set: (v: string) => {
    if (config.value) config.value.network.ServerHost = v;
  },
});
const shareBandwidth = computed({
  get: () => String(config.value?.network.ShareBandwidth ?? 0),
  set: (v: string) => {
    if (config.value) config.value.network.ShareBandwidth = Number(v) || 0;
  },
});
const insecure = computed({
  get: () => config.value?.TLSInsecureSkipVerify ?? false,
  set: (v: boolean) => {
    if (config.value) config.value.TLSInsecureSkipVerify = v;
  },
});
const timezone = computed({
  get: () => config.value?.Timezone ?? "Asia/Shanghai",
  set: (v: string) => {
    if (config.value) config.value.Timezone = v;
  },
});
const autoClearLog = computed({
  get: () => config.value?.AutoClearLog ?? false,
  set: (v: boolean) => {
    if (config.value) config.value.AutoClearLog = v;
  },
});

function eventValue(event: Event): string {
  return String((event.target as HTMLInputElement).value ?? "");
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function loadVersion(): Promise<void> {
  try {
    currentVersion.value = (await api.getStatus()).version || "";
  } catch {
    // 版本读取失败不影响配置编辑
  }
}

async function updateCore(): Promise<void> {
  if (updating.value) return;
  updating.value = true;
  updateResult.value = null;
  updateStage.value = "checking";
  try {
    await api.update();
    for (let i = 0; i < 480; i++) {
      await sleep(750);
      const st = await api.getUpdateStatus();
      updateStage.value = st.stage ?? "";
      if (!st.running && st.done) {
        updateResult.value = {
          ok: st.ok ?? false,
          up_to_date: st.up_to_date ?? false,
          current: st.current ?? "",
          new: st.new ?? "",
          message: st.message ?? "",
        };
        if (st.ok) await loadVersion();
        break;
      }
      if (i === 479) {
        updateResult.value = {
          ok: false,
          up_to_date: false,
          current: "",
          new: "",
          message: t("config.updateTimeout"),
        };
      }
    }
  } catch (e) {
    updateResult.value = {
      ok: false,
      up_to_date: false,
      current: "",
      new: "",
      message: (e as Error).message,
    };
  } finally {
    updating.value = false;
    updateStage.value = "";
  }
}

function eventSelected(event: Event): boolean {
  return Boolean((event.target as HTMLElement & { selected?: boolean }).selected);
}

async function load(): Promise<void> {
  try {
    config.value = await api.getConfig();
  } catch (e) {
    uiStore.notify((e as Error).message);
  }
}

async function save(): Promise<void> {
  if (!config.value) return;
  saving.value = true;
  try {
    await api.saveConfig(config.value);
    uiStore.notify(t("config.saved"));
  } catch (e) {
    uiStore.notify((e as Error).message);
  } finally {
    saving.value = false;
  }
}

function onLangChange(): void {
  uiStore.setLang(langCode.value);
}

function onStyleChange(): void {
  uiStore.setUiStyle(styleCode.value);
}

function onMonetChange(event: Event): void {
  monet.value = eventSelected(event);
  uiStore.setMonetEnabled(monet.value);
}

onMounted(() => {
  load();
  loadVersion();
});
</script>

<template>
  <div>
    <p class="md3-section-title">{{ t("config.network") }}</p>
    <div class="md3-card">
      <md-outlined-text-field
        class="field"
        :label="t('config.tokenLabel')"
        :supporting-text="t('config.tokenSummary')"
        :value="token"
        @input="token = eventValue($event)"
      />
      <md-outlined-text-field
        class="field"
        :label="t('config.nodeName')"
        :supporting-text="t('config.nodeNameSummary')"
        :value="node"
        @input="node = eventValue($event)"
      />
      <md-outlined-text-field
        class="field"
        :label="t('config.serverHost')"
        :value="serverHost"
        @input="serverHost = eventValue($event)"
      />
    </div>

    <p class="md3-section-title">{{ t("config.options") }}</p>
    <div class="md3-card">
      <md-outlined-text-field
        class="field"
        type="number"
        :label="t('config.shareBandwidth')"
        :value="shareBandwidth"
        @input="shareBandwidth = eventValue($event)"
      />
      <div class="md3-row">
        <div class="copy"><strong>{{ t("config.skipTls") }}</strong></div>
        <md-switch :selected="insecure" @change="insecure = eventSelected($event)" />
      </div>
      <hr class="md3-divider" />
      <div class="md3-row">
        <div class="copy"><strong>{{ t("config.autoClearLog") }}</strong></div>
        <md-switch
          :selected="autoClearLog"
          @change="autoClearLog = eventSelected($event)"
        />
      </div>
      <hr class="md3-divider" />
      <md-outlined-text-field
        class="field"
        :label="t('config.timezone')"
        :value="timezone"
        @input="timezone = eventValue($event)"
      />
    </div>

    <p class="md3-section-title">{{ t("config.coreUpdate") }}</p>
    <div class="md3-card">
      <div class="copy">
        <strong>{{ t("config.currentVersion") }}: {{ currentVersion || "-" }}</strong>
        <p class="update-summary">{{ t("config.coreUpdateSummary") }}</p>
      </div>
      <div v-if="updating" class="update-status">
        <md-circular-progress indeterminate class="update-spinner" />
        <span>{{ stageLabel }}</span>
      </div>
      <div
        v-else-if="updateResult"
        class="update-status"
        :class="updateResult.ok ? 'update-ok' : 'update-error'"
      >
        <span v-if="updateResult.ok && updateResult.up_to_date">
          {{ t("config.upToDate") }} ({{ updateResult.current }})
        </span>
        <span v-else-if="updateResult.ok">
          {{ t("config.updated") }}: {{ updateResult.current }} → {{ updateResult.new }}
        </span>
        <span v-else>{{ updateResult.message }}</span>
      </div>
      <div class="md3-actions update-actions">
        <md-filled-button class="grow" :disabled="updating" @click="updateCore">
          {{ updating ? t("config.updating") : t("config.updateToLatest") }}
        </md-filled-button>
      </div>
    </div>

    <p class="md3-section-title">{{ t("config.settings") }}</p>
    <div class="md3-card">
      <div class="md3-field">
        <label class="md3-field-label">{{ t("common.language") }}</label>
        <select v-model="langCode" class="md3-select" @change="onLangChange">
          <option
            v-for="l in uiStore.availableLanguages"
            :key="l.code"
            :value="l.code"
          >
            {{ l.display }}
          </option>
        </select>
      </div>
      <div class="md3-field">
        <label class="md3-field-label">{{ t("common.uiStyle") }}</label>
        <select v-model="styleCode" class="md3-select" @change="onStyleChange">
          <option value="miuix">{{ t("common.miuixStyle") }}</option>
          <option value="md3">{{ t("common.md3Style") }}</option>
        </select>
      </div>
      <hr class="md3-divider" />
      <div class="md3-row">
        <div class="copy"><strong>{{ t("config.monetTheme") }}</strong></div>
        <md-switch :selected="monet" @change="onMonetChange($event)" />
      </div>
    </div>

    <div class="md3-card">
      <div class="md3-actions">
        <md-filled-tonal-icon-button
          :aria-label="t('common.reset')"
          :title="t('common.reset')"
          :disabled="saving"
          @click="load"
        >
          <md-icon><svg viewBox="0 0 24 24"><path :d="ICONS.reset" /></svg></md-icon>
        </md-filled-tonal-icon-button>
        <md-filled-button class="grow" :disabled="saving || !config" @click="save">
          {{ t("common.save") }}
        </md-filled-button>
      </div>
    </div>
  </div>
</template>

<style scoped>
.field {
  width: 100%;
  display: block;
  margin-bottom: 12px;
}

.md3-field {
  margin-bottom: 12px;
}

.md3-field-label {
  display: block;
  margin-bottom: 7px;
  font-size: 13px;
  font-weight: 600;
  color: var(--md-sys-color-on-surface-variant);
}

.md3-select {
  width: 100%;
}

.update-summary {
  margin: 6px 0 0;
  font-size: 13px;
  line-height: 1.5;
  color: var(--md-sys-color-on-surface-variant);
}

.update-status {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-top: 10px;
  font-size: 14px;
  line-height: 1.5;
}

.update-spinner {
  flex: none;
  width: 20px;
  height: 20px;
}

.update-ok {
  color: var(--md-sys-color-primary);
}

.update-error {
  color: var(--md-sys-color-error, #b3261e);
}

.update-actions {
  margin-top: 10px;
}

.update-actions md-filled-button {
  width: 100%;
}
</style>
