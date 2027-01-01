import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'theme.dart';

/// Duas for daily life, starting with the dua between the two
/// prostrations. Content is written for OpenQuran Habit from the
/// cited sources; meanings are plain translations, Bengali first
/// because that is the primary reading layer for our readers.
/// A dua whose exact wording is a personal supplication rather
/// than a Quran verse or hadith text says so in its source.
class DuaAsk {
  const DuaAsk(this.arabic, this.english, this.bengali);

  /// The single Arabic word carrying this ask.
  final String arabic;
  final String english;
  final String bengali;
}

class Dua {
  const Dua({
    required this.id,
    required this.title,
    required this.arabic,
    required this.transliteration,
    required this.english,
    required this.bengali,
    required this.asks,
    required this.significance,
    required this.whenToSay,
    required this.source,
    required this.teaser,
    this.asksTitle = 'Word by word',
  });

  final String id;
  final String title;
  final String arabic;
  final String transliteration;
  final String english;
  final String bengali;

  /// The individual asks inside the dua, in order.
  final List<DuaAsk> asks;
  final String significance;
  final String whenToSay;
  final String source;

  /// One-line summary on the Explore entry card.
  final String teaser;

  /// Heading above the word-by-word breakdown.
  final String asksTitle;
}

/// The dua the Prophet ﷺ said while sitting between the two
/// prostrations (jalsah) in prayer.
const Dua kDuaBetweenSujood = Dua(
  id: 'dua-between-sujood',
  title: 'Dua between the two sujood',
  arabic:
      'اللَّهُمَّ اغْفِرْ لِي وَارْحَمْنِي وَعَافِنِي وَاهْدِنِي وَارْزُقْنِي',
  transliteration:
      "Allahumma-ghfir li, warhamni, wa 'afini, wahdini, warzuqni.",
  english: 'O Allah, forgive me, have mercy on me, grant me '
      'well-being, guide me, and provide for me.',
  bengali: 'হে আল্লাহ, আমাকে ক্ষমা করুন, আমার প্রতি দয়া করুন, '
      'আমাকে সুস্থতা ও নিরাপত্তা দান করুন, আমাকে সঠিক পথ দেখান '
      'এবং আমাকে রিজিক দান করুন।',
  asks: [
    DuaAsk('اغْفِرْ لِي', 'Forgive me', 'আমাকে ক্ষমা করুন'),
    DuaAsk('وَارْحَمْنِي', 'Have mercy on me', 'আমার প্রতি দয়া করুন'),
    DuaAsk(
      'وَعَافِنِي',
      'Grant me well-being',
      'আমাকে সুস্থতা ও নিরাপত্তা দান করুন',
    ),
    DuaAsk('وَاهْدِنِي', 'Guide me', 'আমাকে সঠিক পথ দেখান'),
    DuaAsk('وَارْزُقْنِي', 'Provide for me', 'আমাকে রিজিক দান করুন'),
  ],
  significance: 'In one short sentence you ask Allah for five things '
      'that cover your whole life: forgiveness for what is behind '
      'you, mercy over everything you face, well-being in body and '
      'faith, guidance on the right path, and provision for your '
      'needs. Together they gather the good of this world (dunya) '
      'and the next (akhirah) — nothing essential is left out. '
      'Because it comes in every rakah, you repeat these five asks '
      'many times a day, so they stay at the front of your heart.',
  whenToSay: 'Say it while sitting between the two prostrations in '
      'every rakah: after rising from the first sujood, sit calmly '
      'with your back straight, say this dua, then go down into '
      'the second sujood. Do not rush this sitting — it is a real '
      'part of the prayer, not a pause between movements. Sitting '
      'still for these few words is itself part of praying with '
      'tranquillity.',
  source: 'Sunan Abi Dawud 850, narrated from Ibn Abbas '
      '(may Allah be pleased with him): the Prophet ﷺ used to say '
      'this while sitting between the two prostrations. Graded '
      'hasan. Variant wordings exist in other narrations — for '
      'example At-Tirmidhi 284 includes "wajburni" (mend me) — '
      'so a slightly different wording you may have learned is '
      'also from the Sunnah.',
  teaser: 'Five asks in every rakah — forgiveness, mercy, '
      'well-being, guidance and provision. Tap to read the '
      'meaning and when to say it.',
  asksTitle: 'The five asks, word by word',
);

/// A short personal dua asking Allah to bless one's mother's life.
const Dua kDuaForMother = Dua(
  id: 'dua-for-mother',
  title: 'Dua for my mother',
  arabic: 'اللَّهُمَّ ارْزُقْ أُمِّي بَرَكَةً فِي عُمْرِهَا',
  transliteration: "Allahumma-rzuq ummi barakatan fi 'umriha.",
  english: 'O Allah, grant my mother blessing in her life.',
  bengali: 'হে আল্লাহ, আমার মায়ের জীবনে বরকত দান করুন।',
  asks: [
    DuaAsk('ارْزُقْ', 'Grant / provide', 'দান করুন'),
    DuaAsk('أُمِّي', 'My mother', 'আমার মা'),
    DuaAsk('بَرَكَةً', 'Blessing', 'বরকত'),
    DuaAsk(
      'فِي عُمْرِهَا',
      'In her life / her years',
      'তাঁর জীবনে / তাঁর বয়সে',
    ),
  ],
  significance: 'Our mothers made countless duas for us that we '
      'never heard. This is one small dua back for her. '
      'Barakah (blessing) is more than long years: it is health '
      'and ease in the years she has, a heart at peace, time '
      'filled with good, and a life that keeps bringing her '
      'closer to Allah. The Quran commands kindness to parents '
      'and teaches us to pray for them: "My Lord, have mercy '
      'on them as they raised me when I was small" (17:24). '
      'Asking Allah for your mother is itself an act of '
      'gratitude and love.',
  whenToSay: 'Say it every day for your mother — after salah, '
      'in the morning or evening, or whenever she comes to '
      'mind. It takes a few seconds, so make it a daily habit '
      'rather than waiting for a special occasion. This '
      'wording asks for blessing in her life, so it suits a '
      'mother who is alive; if she has passed away, pray for '
      'Allah\'s mercy and forgiveness for her instead, as in '
      'the Quran\'s dua for parents (17:24).',
  source: 'This exact wording is a personal dua, not a Quran '
      'verse or a hadith text — it is a simple, correct way to '
      'ask Allah in your own supplication. Praying for parents '
      'is taught in the Quran (17:24; also 14:41, where '
      'Ibrahim, peace be upon him, asks forgiveness for his '
      'parents). No special reward is claimed for these '
      'particular words; the good is in remembering your '
      'mother in dua every day.',
  teaser: 'One short dua back for the mother who made countless '
      'duas for you — blessing in her life. Tap to read the '
      'meaning and when to say it.',
);

const List<Dua> kDuas = [kDuaBetweenSujood, kDuaForMother];

/// Bengali via system font fallback, same as the reader: Android
/// ships Noto Sans Bengali, iOS ships Bengali support.
const List<String> _bengaliFallback = [
  'Noto Sans Bengali',
  'Hind Siliguri',
  'Noto Sans',
];

/// Entry card shown near the top of Explore; opens [DuaScreen].
class DuaEntryCard extends StatelessWidget {
  const DuaEntryCard({super.key, this.dua = kDuaBetweenSujood});

  final Dua dua;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(OqRadius.card),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DuaScreen(dua: dua),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.volunteer_activism_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      dua.title,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                dua.arabic,
                textDirection: TextDirection.rtl,
                style: const TextStyle(
                    fontFamily: OqFonts.arabic,
                    fontFamilyFallback: OqFonts.arabicFallback,
                    fontSize: 30, height: 1.9),
              ),
              const SizedBox(height: 6),
              Text(
                dua.teaser,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full dua page: Arabic, transliteration, Bengali and English
/// meaning, the asks word by word, significance, when to
/// say it, and the source.
class DuaScreen extends StatelessWidget {
  const DuaScreen({super.key, this.dua = kDuaBetweenSujood});

  final Dua dua;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(dua.title),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.share),
            onPressed: () => Share.share(
              '${dua.title}\n\n${dua.arabic}\n${dua.transliteration}\n\n'
              '${dua.bengali}\n${dua.english}\n\n'
              '${dua.source}\n\nShared from OpenQuran Habit',
            ),
          ),
        ],
      ),
      body: ContentColumn(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: [
            Card(
              color: scheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      dua.arabic,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontSize: 30,
                        height: 2,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      dua.transliteration,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontStyle: FontStyle.italic,
                        fontSize: 16,
                        height: 1.55,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const _SectionTitle('অর্থ (Bengali meaning)'),
            const SizedBox(height: 6),
            Text(
              dua.bengali,
              style: const TextStyle(
                fontSize: 19,
                height: 1.75,
                fontWeight: FontWeight.w500,
                fontFamilyFallback: _bengaliFallback,
              ),
            ),
            const SizedBox(height: 16),
            const _SectionTitle('Meaning'),
            const SizedBox(height: 6),
            Text(dua.english, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 20),
            _SectionTitle(dua.asksTitle),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < dua.asks.length; i++) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      leading: CircleAvatar(child: Text('${i + 1}')),
                      title: Text(
                        dua.asks[i].arabic,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                            fontFamily: OqFonts.arabic,
                            fontFamilyFallback: OqFonts.arabicFallback,
                            fontSize: 27,
                            height: 1.9),
                      ),
                      subtitle: Text(
                        '${dua.asks[i].bengali} · ${dua.asks[i].english}',
                        style: const TextStyle(
                          fontFamilyFallback: _bengaliFallback,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            const _SectionTitle('Why it matters'),
            const SizedBox(height: 6),
            Text(dua.significance, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 20),
            const _SectionTitle('When to say it'),
            const SizedBox(height: 6),
            Text(dua.whenToSay, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 20),
            const _SectionTitle('Source'),
            const SizedBox(height: 6),
            Text(
              dua.source,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontFamilyFallback: _bengaliFallback,
          ),
    );
  }
}
