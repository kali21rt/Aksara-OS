// Aksara OS: Firefox uses less memory on small computers (4 GB of RAM).
// Only memory settings: site isolation (Fission), the sandbox and every other
// security setting stay as Firefox ships them. Each line is a default, so it can be
// changed in about:config.

// pages kept in memory for the back button (Firefox keeps up to 8)
pref("browser.sessionhistory.max_total_viewers", 2);
// memory cache: 64 MB (Firefox grows it with the RAM)
pref("browser.cache.memory.capacity", 65536);
// processes for ordinary web pages (8 by default)
pref("dom.ipc.processCount", 4);
// unload tabs in the background when the memory runs low
pref("browser.tabs.unloadOnLowMemory", true);
// media cache in memory: 32 MB (64 MB by default)
pref("media.memory_cache_max_size", 32768);
