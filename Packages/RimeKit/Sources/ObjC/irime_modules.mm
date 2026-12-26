// Force the static linker to keep the plugin's module-registration object.
// Loading is still performed by RIME, so finalize/reinitialize stays balanced.
extern void rime_require_module_lua();

extern "C" void IRimeEnsureLuaModule(void) {
  rime_require_module_lua();
}
