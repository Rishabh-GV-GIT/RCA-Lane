import { LightningElement, api } from 'lwc';

const PREFIX = /^\s*APEX_FAILED\s*:\s*/i;

const TYPE_MAP = {
    error: 'error',
    err: 'error',
    failure: 'error',
    failed: 'error',
    warning: 'warning',
    warn: 'warning',
    alert: 'warning',
    info: 'info',
    information: 'info',
    informational: 'info',
    success: 'info'
};

const ICONS = { error: 'utility:ban', warning: 'utility:warning', info: 'utility:info' };

/**
 * Replacement for the standard Product Configurator "Messages" screen component.
 * Shows the same messages but removes the leading "APEX_FAILED :" the platform adds
 * to Apex hook errors.
 */
export default class CleanConfiguratorMessages extends LightningElement {
    @api messages; // collection of ProductConfig.Message from the Data Manager
    @api areMessagesFixed = false;
    @api logRaw = false; // set true in the flow to print the raw payload in the browser console

    selectedType = null; // null = show everything; otherwise 'error' | 'warning' | 'info'

    get allItems() {
        if (this.logRaw) {
            // eslint-disable-next-line no-console
            console.log('cleanConfiguratorMessages raw input:', JSON.stringify(this.messages));
        }
        return this.normalize(this.messages).map((m, i) => ({
            key: `${m.type}-${i}`,
            type: m.type,
            text: m.text,
            icon: ICONS[m.type],
            cls: `msg msg_${m.type}`
        }));
    }

    get items() {
        return this.selectedType
            ? this.allItems.filter((m) => m.type === this.selectedType)
            : this.allItems;
    }

    handleChipClick(event) {
        const type = event.currentTarget.dataset.type;
        // Clicking the active chip again clears the filter.
        this.selectedType = this.selectedType === type ? null : type;
    }

    get hasItems() {
        return this.items.length > 0;
    }

    get containerClass() {
        return this.areMessagesFixed === true || this.areMessagesFixed === 'true'
            ? 'wrap fixed'
            : 'wrap';
    }

    get counts() {
        const c = { error: 0, warning: 0, info: 0 };
        this.allItems.forEach((m) => {
            c[m.type] += 1;
        });
        const chip = (type, label) => {
            const active = this.selectedType === type;
            return {
                type,
                label: `${label} (${c[type]})`,
                icon: ICONS[type],
                pressed: String(active),
                cls: `chip chip_${type}${active ? ' chip_active' : ''}`
            };
        };
        return [chip('error', 'Errors'), chip('warning', 'Warnings'), chip('info', 'Info')];
    }

    clean(text) {
        return String(text == null ? '' : text).replace(PREFIX, '').trim();
    }

    toType(value, fallback) {
        const key = String(value == null ? '' : value).toLowerCase();
        return TYPE_MAP[key] || fallback;
    }

    normalize(raw, fallbackType = 'error') {
        if (raw == null || raw === '') return [];

        if (typeof raw === 'string') {
            const text = this.clean(raw);
            return text ? [{ type: fallbackType, text }] : [];
        }

        if (Array.isArray(raw)) {
            return raw.reduce((all, item) => all.concat(this.normalize(item, fallbackType)), []);
        }

        if (typeof raw === 'object') {
            let text =
                raw.message ?? raw.messageText ?? raw.text ?? raw.description ?? raw.label ?? raw.errorMessage;
            if (text == null) {
                // Unknown field names: fall back to the longest text value so nothing is silently hidden.
                const strings = Object.values(raw).filter((v) => typeof v === 'string' && v.trim());
                strings.sort((a, b) => b.length - a.length);
                text = strings.length ? strings[0] : null;
            }
            if (text == null) return [];
            const type = this.toType(
                raw.type ?? raw.severity ?? raw.messageType ?? raw.level ?? raw.category,
                fallbackType
            );
            const cleaned = this.clean(text);
            return cleaned ? [{ type, text: cleaned }] : [];
        }
        return [];
    }
}