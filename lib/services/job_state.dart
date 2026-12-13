import 'verification_submission.dart';

final jobStates = List<String>.unmodifiable(
  [...VerificationSubmission.practiceStates]..sort(),
);

// Older postings store a free-text location rather than a separate state.
final _states = {
  for (final state in jobStates) state.toLowerCase(): state,
  'pulau pinang': 'Penang',
  'malacca': 'Melaka',
  'n sembilan': 'Negeri Sembilan',
  'negeri 9': 'Negeri Sembilan',
  'kl': 'Kuala Lumpur',
  'sel': 'Selangor',
  'sgor': 'Selangor',
};

const _localities = {
  'Johor': [
    'jb',
    'johor bahru',
    'iskandar puteri',
    'batu pahat',
    'muar',
    'kluang',
    'skudai',
    'kulai',
    'pasir gudang',
  ],
  'Kedah': ['alor setar', 'sungai petani', 'kulim', 'langkawi'],
  'Kelantan': ['kota bharu', 'kubang kerian', 'pasir mas'],
  'Kuala Lumpur': [
    'klcc',
    'bangsar',
    'setapak',
    'kepong',
    'wangsa maju',
    'bukit bintang',
    'mont kiara',
  ],
  'Melaka': ['ayer keroh', 'alor gajah', 'jasin'],
  'Negeri Sembilan': ['seremban', 'nilai', 'port dickson', 'senawang'],
  'Pahang': ['kuantan', 'temerloh', 'bentong', 'cameron highlands'],
  'Penang': [
    'george town',
    'georgetown',
    'bayan lepas',
    'butterworth',
    'bukit mertajam',
  ],
  'Perak': ['ipoh', 'taiping', 'teluk intan', 'manjung', 'sitiawan'],
  'Perlis': ['kangar', 'arau', 'kuala perlis'],
  'Sabah': ['kota kinabalu', 'sandakan', 'tawau', 'lahad datu'],
  'Sarawak': ['kuching', 'miri', 'sibu', 'bintulu', 'kota samarahan'],
  'Selangor': [
    'shah alam',
    'petaling jaya',
    'pj',
    'subang jaya',
    'klang',
    'kajang',
    'bangi',
    'puchong',
    'cyberjaya',
    'rawang',
    'ampang',
    'semenyih',
    'seri kembangan',
    'sepang',
    'kota damansara',
    'gombak',
  ],
  'Terengganu': ['kuala terengganu', 'kemaman', 'dungun', 'besut'],
};

final _cities = {
  for (final entry in _localities.entries)
    for (final city in entry.value) city: entry.key,
};

String? jobState(Map<String, dynamic> job) {
  // Read address components from right to left so street names such as
  // Jalan Perak don't override the city or state at the end of an address.
  for (final field in ['state', 'location']) {
    final value = job[field];
    if (value is! String) continue;
    final parts = value.toLowerCase().split(RegExp(r'[,;\n]'));
    for (final part in parts.reversed) {
      final words = part
          .split(RegExp('[^a-z0-9]+'))
          .where((s) => s.isNotEmpty)
          .toList();
      for (var end = words.length; end > 0; end--) {
        for (var size = 3; size > 0; size--) {
          final start = end - size;
          if (start < 0) continue;
          if (start > 0 &&
              const [
                'jalan',
                'jln',
                'lorong',
                'persiaran',
              ].contains(words[start - 1]))
            continue;
          final key = words.sublist(start, end).join(' ');
          final state = _states[key] ?? _cities[key];
          if (state != null) return state;
        }
      }
    }
  }
  return null;
}
