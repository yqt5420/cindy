import { MessageActionGlyph } from './CompanionMessageActions';
import { ModelBrandIcon } from './ModelBrandIcon';
import { PreferenceOption } from '../services/workspace';
import { effortDisplayLabel } from '../services/unifiedModelPicker';
import { managementText } from '../services/homeManagement';

export const COMPOSER_BUTTON_SIZE: number = 36;
export const COMPOSER_TRAILING_INSET: number = 10;
export const COMPOSER_BORDER_WIDTH: number = 1;

export function permissionIcon(mode: string): Resource {
  switch (mode) {
    case 'ask': case 'default': return $r('app.media.composer_default');
    case 'acceptEdits': return $r('app.media.composer_edit');
    case 'plan': return $r('app.media.composer_plan');
    case 'auto': return $r('app.media.composer_auto');
    case 'bypassPermissions': return $r('app.media.composer_unlock');
    default: return $r('app.media.composer_shield');
  }
}

export function permissionLabel(mode: string, fallback: string = ''): ResourceStr {
  switch (mode) {
    case 'ask': case 'default': return $r('app.string.composer_perm_default');
    case 'acceptEdits': return $r('app.string.composer_perm_acceptedits');
    case 'plan': return $r('app.string.composer_perm_plan');
    case 'auto': return $r('app.string.composer_perm_auto');
    case 'bypassPermissions': return $r('app.string.composer_perm_bypass');
    default: return fallback || mode || $r('app.string.permission_mode');
  }
}

@Component
export struct ComposerButton {
  @Prop icon?: Resource = undefined;
  @Prop glyphSize: number = 16;
  @Prop prominent: boolean = false;
  @Prop borderless: boolean = false;
  @Prop label: ResourceStr = '';
  @Prop available: boolean = true;
  controlId: string = '';
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle }) {
      if (this.icon) {
        MessageActionGlyph({ icon: this.icon, glyphSize: this.glyphSize,
          tint: this.prominent ? $r('app.color.on_action') : $r('app.color.muted') })
      } else {
        Rect().width(10).height(10).radius(2.5).fill($r('app.color.on_action')).accessibilityLevel('no')
      }
    }.id(this.controlId).width(COMPOSER_BUTTON_SIZE).height(COMPOSER_BUTTON_SIZE).padding(0)
      .responseRegion({ x: -4, y: -4, width: 44, height: 44 })
      .backgroundColor(this.prominent ? $r('app.color.action') : this.borderless ? Color.Transparent : $r('app.color.glass_inner_chip'))
      .borderWidth(0)
      .accessibilityText(typeof this.label === 'string' ? this.label : this.getUIContext().getHostContext()!.resourceManager.getStringSync(this.label.id)).enabled(this.available).onClick(this.onTap)
  }
}

@Component
export struct ComposerModelButton {
  @StorageProp('uiTypeScale') private uiScale: number = 1;
  @Prop model: string = '';
  @Prop option?: PreferenceOption = undefined;
  @Prop modelGroupName: string = '';
  @Prop effort: string = '';
  @Prop fast: boolean = false;
  @Prop warning: string = '';
  @Prop locale: string = 'zh-CN';
  @Prop available: boolean = true;
  open: () => void = () => {};
  changeEffort: (effort: string) => void = () => {};

  private modelLabel(): string {
    if (this.modelGroupName) return this.modelGroupName;
    if (!this.model) return this.getUIContext().getHostContext()!.resourceManager.getStringSync($r('app.string.picker_select_model').id);
    return this.option?.title && this.option.title !== this.model ? this.option.title :
      this.model.slice(this.model.lastIndexOf('/') + 1) || this.model;
  }

  private effortLabel(): string {
    if (!this.effort) return '';
    return effortDisplayLabel(this.effort, this.locale, this.option?.effortNames);
  }

  private summary(): string {
    const model = this.modelLabel();
    const level = this.effortLabel();
    return level ? model + ' · ' + level : model;
  }

  private supportsQuickEffort(): boolean {
    return !this.warning && !!this.effort && (this.option?.efforts?.length || 0) >= 2;
  }

  @Builder
  effortMenu() {
    Menu() {
      MenuItemGroup({ header: managementText(this.locale, 'models.options.reasoningEffort') || '推理强度' }) {
        ForEach(this.option?.efforts || [], (level: string) => {
          MenuItem({ content: effortDisplayLabel(level, this.locale, this.option?.effortNames) })
            .selected(level === this.effort)
            .selectIcon(true)
            .onClick(() => {
              if (level !== this.effort) this.changeEffort(level);
            })
        }, (level: string) => level)
      }
    }
  }

  build() {
    if (this.supportsQuickEffort()) {
      Row() {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 5 }) {
            if (this.modelGroupName) {
              SymbolGlyph($r('sys.symbol.wand_and_stars')).fontSize(13).fontColor([$r('app.color.ink')])
            } else if (this.option?.brand) {
              ModelBrandIcon({ brand: this.option.brand, control: 'composer-model', glyphSize: 14 })
            }
            Text(this.modelLabel()).fontSize(12.5 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 140 })
            if (this.fast) { MessageActionGlyph({ icon: $r('app.media.composer_fast'), glyphSize: 13 }) }
          }.padding({ left: 11, right: 6 })
        }.id('choose-model-name').height(COMPOSER_BUTTON_SIZE).padding(0).backgroundColor(Color.Transparent)
          .responseRegion({ x: 0, y: -4, width: '100%', height: 44 })
          .accessibilityText(this.modelLabel()).enabled(this.available).onClick(this.open)
        Row().width(1).height(14).backgroundColor($r('app.color.line'))
        Button({ type: ButtonType.Normal }) {
          Row({ space: 3 }) {
            Text(this.effortLabel()).fontSize(12.5 * this.uiScale).fontWeight(FontWeight.Medium).fontColor($r('app.color.muted')).maxLines(1)
            SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(10).fontColor([$r('app.color.faint')])
          }.padding({ left: 6, right: 10 })
        }.id('choose-effort').height(COMPOSER_BUTTON_SIZE).padding(0).backgroundColor(Color.Transparent)
          .responseRegion({ x: 0, y: -4, width: '100%', height: 44 })
          .accessibilityText(this.effortLabel()).enabled(this.available).bindMenu(this.effortMenu())
      }.height(COMPOSER_BUTTON_SIZE).borderRadius(COMPOSER_BUTTON_SIZE / 2)
        .backgroundColor($r('app.color.glass_inner_chip'))
        .borderWidth(0.5).borderColor($r('app.color.glass_rim_soft'))
        .opacity(this.available ? 1 : 0.5).constraintSize({ maxWidth: 256 })
    } else {
      Button({ type: ButtonType.Capsule }) {
        Row({ space: 5 }) {
          if (this.warning) {
            SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill')).fontSize(13).fontColor([$r('app.color.danger')])
          } else if (this.modelGroupName) {
            SymbolGlyph($r('sys.symbol.wand_and_stars')).fontSize(13).fontColor([$r('app.color.ink')])
          } else if (this.option?.brand) {
            ModelBrandIcon({ brand: this.option.brand, control: 'composer-model', glyphSize: 14 })
          }
          Text(this.modelLabel())
            .fontSize(12.5 * this.uiScale).fontWeight(FontWeight.Medium)
            .fontColor(this.warning ? $r('app.color.danger') : $r('app.color.ink'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          if (this.effortLabel()) {
            Text('· ' + this.effortLabel())
              .fontSize(12.5 * this.uiScale).fontWeight(FontWeight.Regular)
              .fontColor(this.warning ? $r('app.color.danger') : $r('app.color.muted'))
              .maxLines(1).flexShrink(0)
          }
          if (this.fast && !this.warning) { MessageActionGlyph({ icon: $r('app.media.composer_fast'), glyphSize: 13 }) }
          SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(10).fontColor([this.warning ? $r('app.color.danger') : $r('app.color.faint')])
        }.alignItems(VerticalAlign.Center)
      }.id('choose-model').height(COMPOSER_BUTTON_SIZE).constraintSize({ maxWidth: '100%' })
        .padding({ left: 11, right: 10 })
        .responseRegion({ x: 0, y: -4, width: '100%', height: 44 })
        .backgroundColor($r('app.color.glass_inner_chip'))
        .borderWidth(this.warning ? 1 : 0.5)
        .borderColor(this.warning ? $r('app.color.danger') : $r('app.color.glass_rim_soft'))
        .accessibilityText(this.summary()).enabled(this.available).opacity(this.available ? 1 : 0.5).onClick(this.open)
    }
  }
}
