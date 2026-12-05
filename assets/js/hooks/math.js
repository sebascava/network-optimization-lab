import renderMathInElement from "katex/contrib/auto-render"

const KATEX_OPTIONS = {
  delimiters: [
    {left: "$$", right: "$$", display: true},
    {left: "$", right: "$", display: false},
  ],
  output: "htmlAndMathml",
  throwOnError: false,
}

export const Math = {
  mounted() {
    this.renderMath()
  },
  updated() {
    this.renderMath()
  },
  renderMath() {
    renderMathInElement(this.el, KATEX_OPTIONS)
  },
}
