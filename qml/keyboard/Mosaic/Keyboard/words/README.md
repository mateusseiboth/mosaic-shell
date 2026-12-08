Word lists for Word Flow (swipe typing), most frequent word first, one per
line, at most 30 000 per language. Derived from
[FrequencyWords](https://github.com/hermitdave/FrequencyWords) by Hermit Dave
(MIT License; counts from OpenSubtitles 2018), lower-cased, letters only.

- `en_US.txt`: words the Hunspell `en_US` dictionary accepts.
- `pt_BR.txt`: without words only the English dictionary knows, and without
  an unaccented spelling when the accented one is at least 20 times as
  frequent ("amanha" for "amanhã"; "esta" and "está" both stay).

Rude words are moved to the end of both lists: still typeable, but they only
come up for a clear trace.
