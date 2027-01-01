.section .rodata
.align 16
.global f_startup_ini, f_startup_ini_end
f_startup_ini:
.incbin "build/startup.ini"
f_startup_ini_end:
.align 16
.global f_main_css, f_main_css_end
f_main_css:
.incbin "build/main.css"
f_main_css_end:
.align 16
.global f_modmanager, f_modmanager_end
f_modmanager:
.incbin "build/modmanager.js"
f_modmanager_end:
.align 16
.global f_rt_modules, f_rt_modules_end
f_rt_modules:
.incbin "build/rt-modules.js"
f_rt_modules_end:
.align 16
.global f_ps5repo_zip, f_ps5repo_zip_end
f_ps5repo_zip:
.incbin "build/ps5repo.zip"
f_ps5repo_zip_end:
.align 16
.global f_index_html, f_index_html_end
f_index_html:
.incbin "build/index.html"
f_index_html_end:
.align 16
