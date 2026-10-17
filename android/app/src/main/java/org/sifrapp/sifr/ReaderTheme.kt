package org.sifrapp.sifr

data class ReaderTheme(val key: String, val title: String, val background: String, val detail: String, val foreground: String) {
    val light get() = key in setOf("paper", "linen", "sand")
    val family get() = if (light) "Light" else if (key in setOf("obsidian","onyx","eclipse","abyss","carbon","soot","blackPearl","void")) "Black gradients" else "Dark"
    companion object {
        val all = listOf(
            ReaderTheme("obsidian","Obsidian","#060709","#1a1d26","#ccd1d6"),
            ReaderTheme("onyx","Onyx","#080706","#24201a","#d6ccbd"),
            ReaderTheme("eclipse","Eclipse","#08060a","#211729","#d4c9d6"),
            ReaderTheme("abyss","Abyss","#05080a","#0f1f29","#ccd1d6"),
            ReaderTheme("carbon","Carbon","#060606","#212121","#ccd1d6"),
            ReaderTheme("soot","Soot","#0a0605","#291711","#d6ccbd"),
            ReaderTheme("blackPearl","Black Pearl","#050908","#12241f","#c7d4cc"),
            ReaderTheme("void","Void","#040506","#0e121f","#ccd1d6"),
            ReaderTheme("dusk","Dusk","#262933","#262933","#e6e6e0"),
            ReaderTheme("slate","Slate","#303840","#303840","#d9e3e6"),
            ReaderTheme("ocean","Ocean","#1a2e38","#243b47","#d9e3e6"),
            ReaderTheme("forest","Forest","#1f3029","#1f3029","#dbe6d9"),
            ReaderTheme("cocoa","Cocoa","#362921","#362921","#e8decc"),
            ReaderTheme("charcoal","Charcoal","#262624","#262624","#e8decc"),
            ReaderTheme("night","Night","#0e0f11","#0e0f11","#e6e6e0"),
            ReaderTheme("ink","Ink","#141a21","#141a21","#d9e3e6"),
            ReaderTheme("midnight","Midnight","#121a30","#242e4d","#d9e3e6"),
            ReaderTheme("graphite","Graphite","#2b2e30","#333638","#e6e6e0"),
            ReaderTheme("plum","Plum","#302130","#452e45","#e8dbe6"),
            ReaderTheme("aubergine","Aubergine","#1f1624","#1f1624","#e8dbe6"),
            ReaderTheme("moss","Moss","#292e1c","#292e1c","#dbe6d9"),
            ReaderTheme("espresso","Espresso","#241b14","#2e241c","#e8decc"),
            ReaderTheme("aurora","Aurora","#14242b","#243d38","#dbe6d9"),
            ReaderTheme("ember","Ember","#2e1b17","#4a2e1f","#e8decc"),
            ReaderTheme("tide","Tide","#0e1f26","#1a3b40","#d9e3e6"),
            ReaderTheme("fjord","Fjord","#172130","#2e384d","#d9e3e6"),
            ReaderTheme("nebula","Nebula","#1a142e","#38294f","#e8dbe6"),
            ReaderTheme("velvet","Velvet","#241424","#45293d","#e8dbe6"),
            ReaderTheme("burgundy","Burgundy","#29131a","#4a242b","#e8dbe6"),
            ReaderTheme("copper","Copper","#211812","#473321","#e8decc"),
            ReaderTheme("pine","Pine","#111f1a","#263b2b","#dbe6d9"),
            ReaderTheme("moonlight","Moonlight","#1a1f29","#363845","#d9e3e6"),
            ReaderTheme("paper","Paper","#f7f5eb","#f7f5eb","#292621"),
            ReaderTheme("linen","Linen","#e8e0d1","#e8e0d1","#292621"),
            ReaderTheme("sand","Sand","#d9ccb3","#d9ccb3","#292621")
        )
        fun named(key: String?) = all.firstOrNull { it.key == key } ?: all.first { it.key == "midnight" }
    }
}
