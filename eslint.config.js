import js from "@eslint/js"
import hooks from "eslint-plugin-react-hooks"
import globals from "globals"
import tseslint from "typescript-eslint"

export default tseslint.config(
  js.configs.recommended,
  ...tseslint.configs.recommended,
  {
    files: ["frontend/**/*.{ts,tsx}"],
    languageOptions: { globals: globals.browser },
    ...hooks.configs.flat.recommended,
  },
  { files: ["*.config.js"], languageOptions: { globals: globals.node } },
)
