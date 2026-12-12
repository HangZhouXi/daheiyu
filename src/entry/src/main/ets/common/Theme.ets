/**
 * 官方 chat-demo 的设计变量（取自其 theme.css）。
 *
 * 浅色：
 *   bg-base            #FFFFFF
 *   sidebar-fill       #F9FAFB  (neutral-bluish-50)
 *   bubble             #EDF3FE  (blue-50)
 *   label-primary      #0F1115  (neutral-bluish-1000)
 *   label-secondary    #61666B  (neutral-bluish-700)
 *   brand              #3964FE  (blue-500)
 *   border-l1          rgba(0,0,0,0.04)
 *
 * 深色：
 *   bg-base            #151517  (neutral-bluish-950)
 *   sidebar-fill       #1B1B1C  (neutral-bluish-900)
 *   bubble             #2C2C2E  (neutral-bluish-850)
 *   label-primary      #F9FAFB  (neutral-bluish-50)
 *   label-secondary    #CFD3D6  (neutral-bluish-300)
 *   brand              #5686FE  (blue-450)
 *   border-l1          rgba(255,255,255,0.06)
 */
export class Theme {
  static bgBase(dark: boolean): string {
    return dark ? '#151517' : '#FFFFFF';
  }

  static sidebarFill(dark: boolean): string {
    return dark ? '#1B1B1C' : '#F9FAFB';
  }

  static bubble(dark: boolean): string {
    return dark ? '#2C2C2E' : '#EDF3FE';
  }

  static labelPrimary(dark: boolean): string {
    return dark ? '#F9FAFB' : '#0F1115';
  }

  static labelSecondary(dark: boolean): string {
    return dark ? '#CFD3D6' : '#61666B';
  }

  static labelTertiary(dark: boolean): string {
    return dark ? '#81858C' : '#9AA0A6';
  }

  static brand(dark: boolean): string {
    return dark ? '#5686FE' : '#3964FE';
  }

  static borderL1(dark: boolean): string {
    return dark ? '#FFFFFF10' : '#0000000A';
  }

  static elevated(dark: boolean): string {
    return dark ? '#43454A' : '#FFFFFF';
  }

  static hover(dark: boolean): string {
    return dark ? '#2C2C2E' : '#EBEEF2';
  }

  static codeBg(dark: boolean): string {
    return dark ? '#1B1B1C' : '#F9FAFB';
  }

  static inputFill(dark: boolean): string {
    return dark ? '#1B1B1C' : '#FFFFFF';
  }
}
