<!-- SPDX-License-Identifier: Apache-2.0 -->
<script setup lang="ts">
import { computed, onMounted, ref } from "vue";
import { useI18n } from "vue-i18n";
import {
  MiuixCard,
  MiuixSmallTitle,
  MiuixBasicComponent,
  MiuixSwitch,
  MiuixInput,
  MiuixButton,
  MiuixIcon,
  MiuixIconButton,
  MiuixProgressIndicator,
} from "miuix-vue";
import { Refresh, Settings } from "miuix-vue/icons";
import { api } from "../../../lib/api";
import { uiStore } from "../../../lib/stores/uiStore";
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

// UI 偏好 (设置段)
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

function onMonetChange(): void {
  uiStore.setMonetEnabled(monet.value);
}

onMounted(() => {
  load();
  loadVersion();
});
</script>

<template>
  <div class="page">
    <MiuixSmallTitle :text="t('config.network')" />
    <MiuixCard class="card">
      <MiuixBasicComponent
        :title="t('config.tokenLabel')"
        :summary="t('config.tokenSummary')"
      >
        <template #start>
          <MiuixIcon :icon="Settings" weight="medium" />
        </template>
        <template #bottom>
          <MiuixInput
            v-model="token"
            :aria-label="t('config.tokenLabel')"
            :placeholder="t('config.tokenPlaceholder')"
          />
        </template>
      </MiuixBasicComponent>
      <MiuixBasicComponent
        :title="t('config.nodeName')"
        :summary="t('config.nodeNameSummary')"
      >
        <template #bottom>
          <MiuixInput v-model="node" :aria-label="t('config.nodeName')" />
        </template>
      </MiuixBasicComponent>
      <MiuixBasicComponent :title="t('config.serverHost')">
        <template #bottom>
          <MiuixInput v-model="serverHost" :aria-label="t('config.serverHost')" />
        </template>
      </MiuixBasicComponent>
    </MiuixCard>

    <MiuixSmallTitle :text="t('config.options')" />
    <MiuixCard class="card">
      <MiuixBasicComponent :title="t('config.shareBandwidth')">
        <template #bottom>
          <MiuixInput
            v-model="shareBandwidth"
            :aria-label="t('config.shareBandwidth')"
            inputmode="numeric"
          />
        </template>
      </MiuixBasicComponent>
      <MiuixBasicComponent :title="t('config.skipTls')">
        <template #end>
          <MiuixSwitch v-model="insecure" />
        </template>
      </MiuixBasicComponent>
      <MiuixBasicComponent :title="t('config.autoClearLog')">
        <template #end>
          <MiuixSwitch v-model="autoClearLog" />
        </template>
      </MiuixBasicComponent>
      <MiuixBasicComponent :title="t('config.timezone')">
        <template #bottom>
          <MiuixInput v-model="timezone" :aria-label="t('config.timezone')" />
        </template>
      </MiuixBasicComponent>
    </MiuixCard>

    <MiuixSmallTitle :text="t('config.coreUpdate')" />
    <MiuixCard class="card">
      <MiuixBasicComponent
        :title="t('config.currentVersion')"
        :summary="currentVersion || '-'"
      >
        <template #bottom>
          <p class="update-summary">{{ t("config.coreUpdateSummary") }}</p>
          <p v-if="updating" class="update-status update-running">
            <MiuixProgressIndicator
              type="infinite"
              :size="16"
              :stroke-width="2"
              class="update-spinner"
            />
            <span>{{ stageLabel }}</span>
          </p>
          <p
            v-else-if="updateResult"
            class="update-status"
            :class="updateResult.ok ? 'update-ok' : 'update-error'"
          >
            <template v-if="updateResult.ok && updateResult.up_to_date">
              {{ t("config.upToDate") }} ({{ updateResult.current }})
            </template>
            <template v-else-if="updateResult.ok">
              {{ t("config.updated") }}: {{ updateResult.current }} → {{ updateResult.new }}
            </template>
            <template v-else>{{ updateResult.message }}</template>
          </p>
          <MiuixButton
            type="primary"
            class="update-button"
            :disabled="updating"
            @click="updateCore"
          >
            {{ updating ? t("config.updating") : t("config.updateToLatest") }}
          </MiuixButton>
        </template>
      </MiuixBasicComponent>
    </MiuixCard>

    <MiuixSmallTitle :text="t('config.settings')" />
    <MiuixCard class="card">
      <MiuixBasicComponent :title="t('common.language')">
        <template #bottom>
          <select v-model="langCode" class="native-select" @change="onLangChange">
            <option
              v-for="l in uiStore.availableLanguages"
              :key="l.code"
              :value="l.code"
            >
              {{ l.display }}
            </option>
          </select>
        </template>
      </MiuixBasicComponent>
      <MiuixBasicComponent :title="t('common.uiStyle')">
        <template #bottom>
          <select v-model="styleCode" class="native-select" @change="onStyleChange">
            <option value="miuix">{{ t("common.miuixStyle") }}</option>
            <option value="md3">{{ t("common.md3Style") }}</option>
          </select>
        </template>
      </MiuixBasicComponent>
      <MiuixBasicComponent :title="t('config.monetTheme')">
        <template #end>
          <MiuixSwitch v-model="monet" @update:model-value="onMonetChange" />
        </template>
      </MiuixBasicComponent>
    </MiuixCard>

    <MiuixCard class="card action-card">
      <div class="action-bar">
        <MiuixIconButton
          :aria-label="t('common.reset')"
          :title="t('common.reset')"
          :disabled="saving"
          @click="load"
        >
          <MiuixIcon :icon="Refresh" :size="22" />
        </MiuixIconButton>
        <MiuixButton
          type="primary"
          class="grow"
          :disabled="saving || !config"
          @click="save"
        >
          {{ t("common.save") }}
        </MiuixButton>
      </div>
    </MiuixCard>
  </div>
</template>

<style scoped>
.action-card {
  overflow: visible;
}

.action-bar {
  min-height: 56px;
  padding: 8px;
  display: flex;
  align-items: center;
  gap: 10px;
}

.action-bar .grow {
  flex: 1;
}

.native-select {
  width: 100%;
  padding: 10px 12px;
  border-radius: 12px;
  border: 1px solid var(--m-color-outline-variant, rgba(0, 0, 0, 0.2));
  background: var(--m-color-surface-container, transparent);
  color: var(--m-color-on-surface);
  font-size: 14px;
}

.update-summary {
  margin: 0 0 8px;
  font-size: 13px;
  line-height: 1.5;
  color: var(--m-color-on-surface-variant);
}

.update-status {
  margin: 4px 0 8px;
  font-size: 13px;
  line-height: 1.5;
}

.update-running {
  display: flex;
  align-items: center;
  gap: 8px;
}

.update-spinner {
  flex: none;
}

.update-ok {
  color: var(--m-color-primary);
}

.update-error {
  color: var(--m-color-error, #b3261e);
}

.update-button {
  width: 100%;
  margin-top: 4px;
}
</style>
