-- Legacy loader path: makes sure the ps5dev extension is loaded even when the
-- engine does not auto-load extensions shipped inside a mod zip.
setExtensionUnloadMode('ps5dev', 'manual')
extensions.load('ps5dev')
