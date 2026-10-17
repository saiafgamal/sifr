package org.sifrapp.sifr

object DemoArticles {
    fun all(): List<Article> {
        val english = """<h2>A calmer place for good writing</h2>
        <p>A reading list is a promise to return to something worth your attention. Sifr gives that promise a home: a small library that stays on your device and is ready whenever you are.</p>
        <p>Good reading deserves room to breathe. Choose a comfortable typeface, adjust the size, and settle into a theme that suits the light around you.</p>
        <h2>Keep the passages that matter</h2>
        <p>Select a sentence and save a highlight. Your annotations stay with the article, and the page stays in place while the highlight appears.</p>
        <p>Your library belongs to you. Organize articles into folders, add a few useful tags, and return to the ideas that matter.</p>
        <blockquote>Read at your own pace. Keep what matters.</blockquote>
        <h2>A library that travels</h2><p>Export a backup when you want to move your library. Reading progress, notes, and highlights stay together with the articles they belong to.</p>
        <p>English and Arabic can share one reading list. Each article follows its natural direction, and you can override that choice from the article menu.</p>"""
        val arabic = """<h2>مساحة هادئة للقراءة</h2>
        <p>تبدأ القراءة الجيدة بلحظة نمنح فيها النص انتباهنا. نحفظ مقالة لوقت لاحق، ثم نعود إليها حين يتسع اليوم للأفكار والتأمل. في سِفر تبقى المقالات محفوظة على جهازك لتقرأها بالوتيرة التي تناسبك.</p>
        <p>يمكنك اختيار خط مريح وتغيير حجم النص والمسافة بين السطور. وتمنحك السمات الفاتحة والداكنة طريقة بسيطة لتكييف صفحة القراءة مع الضوء من حولك.</p>
        <h2>احتفظ بما يستحق العودة</h2>
        <p>حدد جملة من المقالة واحفظها كتظليل. تبقى ملاحظاتك مرتبطة بالنص، ويظهر التظليل في الصفحة من دون إعادة تحميل المقالة أو فقدان موضع القراءة.</p>
        <p>تساعدك المجلدات والوسوم على ترتيب مكتبتك. ويمكن أن تجتمع المقالات العربية والإنجليزية في القائمة نفسها، مع احتفاظ كل مقالة باتجاه القراءة المناسب لها.</p>
        <blockquote>اقرأ على مهل، واحتفظ بالأفكار التي تعني لك شيئاً.</blockquote>
        <h2>مكتبتك قريبة منك</h2><p>عندما تريد نقل المكتبة، يمكنك تصدير نسخة احتياطية تشمل المقالات والملاحظات والتظليلات. هذه مقالة تجريبية مكتوبة لشرح التطبيق، وليست جزءاً من مكتبة شخصية.</p>"""
        return listOf(
            Article(url="https://example.com/sifr/reading",title="A quieter place to read",author="Sifr · Demo article",content=HtmlPolicy.text(english),readerHTML=english,folder="Essays",tags=mutableListOf("Reading","English")),
            Article(url="https://example.com/sifr/arabic",title="مساحة هادئة للقراءة",author="سِفر · مقالة تجريبية",content=HtmlPolicy.text(arabic),readerHTML=arabic,folder="Essays",tags=mutableListOf("Reading","Arabic"))
        )
    }
}
