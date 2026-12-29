import DefaultTheme from 'vitepress/theme'
import type { Theme } from 'vitepress'
import PackageBrowser from './components/PackageBrowser.vue'
import VariantRecommender from './components/VariantRecommender.vue'
import './custom.css'

export default {
  extends: DefaultTheme,
  enhanceApp({ app }) {
    app.component('PackageBrowser', PackageBrowser)
    app.component('VariantRecommender', VariantRecommender)
  },
} satisfies Theme
