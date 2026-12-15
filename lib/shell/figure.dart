/// [n] with its thousands grouped, as 12,480.
String figure(int n) {
  final grouped = n.abs().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return n < 0 ? '-$grouped' : grouped;
}
