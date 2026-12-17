import 'dart:math';

enum GeneratorMode {
  random,
  passphrase,
}

class RandomPasswordOptions {
  const RandomPasswordOptions({
    this.length = 20,
    this.includeUppercase = true,
    this.includeLowercase = true,
    this.includeNumbers = true,
    this.includeSymbols = true,
    this.excludeAmbiguous = false,
  });

  final int length;
  final bool includeUppercase;
  final bool includeLowercase;
  final bool includeNumbers;
  final bool includeSymbols;
  final bool excludeAmbiguous;

  RandomPasswordOptions copyWith({
    int? length,
    bool? includeUppercase,
    bool? includeLowercase,
    bool? includeNumbers,
    bool? includeSymbols,
    bool? excludeAmbiguous,
  }) {
    return RandomPasswordOptions(
      length: length ?? this.length,
      includeUppercase: includeUppercase ?? this.includeUppercase,
      includeLowercase: includeLowercase ?? this.includeLowercase,
      includeNumbers: includeNumbers ?? this.includeNumbers,
      includeSymbols: includeSymbols ?? this.includeSymbols,
      excludeAmbiguous: excludeAmbiguous ?? this.excludeAmbiguous,
    );
  }
}

class PassphraseOptions {
  const PassphraseOptions({
    this.wordCount = 5,
    this.separator = '-',
    this.capitalizeWords = false,
    this.appendNumber = true,
  });

  final int wordCount;
  final String separator;
  final bool capitalizeWords;
  final bool appendNumber;

  PassphraseOptions copyWith({
    int? wordCount,
    String? separator,
    bool? capitalizeWords,
    bool? appendNumber,
  }) {
    return PassphraseOptions(
      wordCount: wordCount ?? this.wordCount,
      separator: separator ?? this.separator,
      capitalizeWords: capitalizeWords ?? this.capitalizeWords,
      appendNumber: appendNumber ?? this.appendNumber,
    );
  }
}

/// Cryptographically secure password and Diceware-style passphrase generator.
class PasswordGenerator {
  PasswordGenerator._();

  static final _rand = Random.secure();

  static const _lower = 'abcdefghijklmnopqrstuvwxyz';
  static const _lowerClean = 'abcdefghjkmnpqrstuvwxyz';
  static const _upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const _upperClean = 'ABCDEFGHJKMNPQRSTUVWXYZ';
  static const _digits = '0123456789';
  static const _digitsClean = '23456789';
  static const _symbols = r'!@#$%^&*()-_=+[]{}|;:,.<>?';

  static String generateRandom(RandomPasswordOptions options) {
    final pools = <String>[];
    if (options.includeLowercase) {
      pools.add(options.excludeAmbiguous ? _lowerClean : _lower);
    }
    if (options.includeUppercase) {
      pools.add(options.excludeAmbiguous ? _upperClean : _upper);
    }
    if (options.includeNumbers) {
      pools.add(options.excludeAmbiguous ? _digitsClean : _digits);
    }
    if (options.includeSymbols) {
      pools.add(_symbols);
    }
    if (pools.isEmpty) {
      pools.add(_lower);
    }

    final targetLength = options.length.clamp(8, 64);
    final combined = pools.join();
    final chars = <String>[];

    // Guarantee at least one character from each enabled class.
    for (final pool in pools) {
      if (chars.length < targetLength) {
        chars.add(pool[_rand.nextInt(pool.length)]);
      }
    }
    while (chars.length < targetLength) {
      chars.add(combined[_rand.nextInt(combined.length)]);
    }

    // Fisher-Yates shuffle using Random.secure().
    for (var i = chars.length - 1; i > 0; i--) {
      final j = _rand.nextInt(i + 1);
      final tmp = chars[i];
      chars[i] = chars[j];
      chars[j] = tmp;
    }

    return chars.join();
  }

  static String generatePassphrase(PassphraseOptions options) {
    final count = options.wordCount.clamp(3, 8);
    final words = <String>[];

    for (var i = 0; i < count; i++) {
      var word = _wordlist[_rand.nextInt(_wordlist.length)];
      if (options.capitalizeWords) {
        word = '${word[0].toUpperCase()}${word.substring(1)}';
      }
      words.add(word);
    }

    if (options.appendNumber) {
      final idx = _rand.nextInt(words.length);
      words[idx] = '${words[idx]}${_rand.nextInt(90) + 10}';
    }

    return words.join(options.separator);
  }

  /// Curated offline wordlist of distinct, easy-to-type English words.
  static const List<String> _wordlist = [
    'acorn', 'admire', 'agate', 'alder', 'alpine', 'amber', 'anchor', 'anvil',
    'apricot', 'arcade', 'arctic', 'arrow', 'aspen', 'atlas', 'aurora', 'autumn',
    'avalanche', 'azimuth', 'badger', 'bamboo', 'banjo', 'banyan', 'barley',
    'basalt', 'beacon', 'beaver', 'birch', 'bison', 'blazer', 'blossom', 'bobcat',
    'boulder', 'bramble', 'breeze', 'bridge', 'bronze', 'brook', 'buffalo',
    'cabin', 'cactus', 'cairn', 'calico', 'camber', 'candle', 'canopy', 'canyon',
    'caribou', 'cascade', 'castle', 'cedar', 'celadon', 'chalice', 'chapel',
    'chisel', 'cinder', 'cipher', 'citadel', 'citron', 'cliff', 'clover', 'cobalt',
    'comet', 'compass', 'condor', 'copper', 'coral', 'cornet', 'cosmos', 'cougar',
    'crater', 'creek', 'crimson', 'crocus', 'crystal', 'curlew', 'cypress',
    'dagger', 'dahlia', 'dawn', 'delta', 'desert', 'diadem', 'dolphin', 'domino',
    'drifter', 'drizzle', 'dune', 'dynamo', 'eagle', 'eclipse', 'eddy', 'egret',
    'elder', 'ember', 'emerald', 'enigma', 'equinox', 'ermine', 'estuary',
    'falcon', 'fathom', 'fennel', 'fern', 'ferret', 'fiddle', 'fjord', 'flint',
    'flute', 'forest', 'fossil', 'foundry', 'foxglove', 'fresco', 'frost',
    'galaxy', 'galleon', 'garnet', 'gazelle', 'gecko', 'geyser', 'ginger',
    'glacier', 'glade', 'glider', 'gopher', 'granite', 'gravel', 'griffin',
    'grotto', 'grove', 'halcyon', 'hammer', 'harbor', 'harvest', 'hawthorn',
    'hazel', 'heather', 'helium', 'hemlock', 'heron', 'hickory', 'horizon',
    'hornet', 'husky', 'hyacinth', 'ibex', 'icicle', 'iguana', 'indigo', 'ingot',
    'inlet', 'iris', 'ironwood', 'island', 'ivory', 'jackal', 'jade', 'jaguar',
    'jasmine', 'jasper', 'javelin', 'juniper', 'kayak', 'kelp', 'kestrel',
    'kettle', 'kodiak', 'lagoon', 'lantern', 'larch', 'lark', 'laurel', 'lava',
    'lemur', 'lichen', 'lilac', 'limpet', 'linden', 'linnet', 'lizard', 'locket',
    'locust', 'lotus', 'lumber', 'lunar', 'lynx', 'magma', 'magnet', 'magpie',
    'mallow', 'mammoth', 'mandolin', 'mango', 'mantis', 'maple', 'marble',
    'marigold', 'marlin', 'marmot', 'marsh', 'marten', 'meadow', 'mercury',
    'merlin', 'mesa', 'meteor', 'mica', 'millstone', 'mimosa', 'minnow', 'mirage',
    'mistle', 'monarch', 'monsoon', 'moraine', 'moss', 'mulberry', 'mustang',
    'myrtle', 'narwhal', 'nebula', 'nectar', 'needle', 'newt', 'nickel', 'nimbus',
    'nomad', 'nutmeg', 'oasis', 'obelisk', 'obsidian', 'ocelot', 'ochre', 'olive',
    'omega', 'onyx', 'opal', 'oracle', 'orchard', 'orchid', 'oriole', 'osprey',
    'otter', 'outpost', 'owl', 'oyster', 'paladin', 'palm', 'panther', 'papaya',
    'paradox', 'parapet', 'parrot', 'pebble', 'pelican', 'pendulum', 'peony',
    'pepper', 'peregrine', 'peridot', 'petal', 'pewter', 'phantom', 'phoenix',
    'picket', 'pigeon', 'pillar', 'pinecone', 'pinnacle', 'pioneer', 'pistachio',
    'planet', 'plover', 'plume', 'polaris', 'pomelo', 'poplar', 'porpoise',
    'portal', 'prairie', 'prism', 'prowler', 'puffin', 'pulsar', 'puma', 'pumice',
    'python', 'quail', 'quantum', 'quarry', 'quartz', 'quasar', 'quince', 'quiver',
    'rabbit', 'raccoon', 'radish', 'raptor', 'raven', 'redwood', 'reef', 'relic',
    'ridge', 'ripple', 'river', 'robin', 'rocket', 'rosemary', 'rowan', 'ruby',
    'russet', 'sable', 'saffron', 'sage', 'salmon', 'sandbar', 'sapphire',
    'sardine', 'saturn', 'savanna', 'scarab', 'schooner', 'scorpion', 'sequoia',
    'serval', 'shale', 'shamrock', 'shelter', 'sherbet', 'shingle', 'sierra',
    'signal', 'silica', 'silver', 'siskin', 'skylark', 'slate', 'solstice',
    'sorrel', 'sparrow', 'specter', 'spindle', 'spruce', 'starfish', 'starling',
    'steeple', 'stirling', 'stone', 'stork', 'stratus', 'summit', 'sundial',
    'sunflower', 'swallow', 'sycamore', 'talon', 'tamarack', 'tangerine', 'tapir',
    'tartan', 'teak', 'tempest', 'terrace', 'thistle', 'thrush', 'thunder',
    'thyme', 'timber', 'topaz', 'tornado', 'tortoise', 'toucan', 'trident',
    'trillium', 'triton', 'tundra', 'tungsten', 'turmeric', 'turtle', 'twilight',
    'umber', 'unicorn', 'upland', 'urchin', 'valley', 'vanguard', 'velvet',
    'verbena', 'vertex', 'vesper', 'viking', 'violet', 'viper', 'vortex',
    'voyager', 'walnut', 'walrus', 'warbler', 'warden', 'waterfall', 'weasel',
    'whirlpool', 'willow', 'wisteria', 'wombat', 'woodland', 'wren', 'yarrow',
    'yucca', 'zenith', 'zephyr', 'zircon',
  ];
}
