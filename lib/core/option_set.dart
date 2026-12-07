/// Swift-like OptionSet implementation for Dart.
///
/// Provides bitmask-based set operations for enum-like values.
abstract class OptionSet<T extends int> {
  final int rawValue;

  const OptionSet(this.rawValue);

  /// Whether this set contains the given element
  bool contains(OptionSet<T> element) => (rawValue & element.rawValue) != 0;

  /// Union of this set with another
  OptionSet<T> union(OptionSet<T> other) => create((rawValue | other.rawValue) as T);

  /// Intersection of this set with another
  OptionSet<T> intersection(OptionSet<T> other) => create((rawValue & other.rawValue) as T);

  /// Difference of this set with another
  OptionSet<T> subtracting(OptionSet<T> other) => create((rawValue & ~other.rawValue) as T);

  /// Symmetric difference
  OptionSet<T> symmetricDifference(OptionSet<T> other) =>
      create((rawValue ^ other.rawValue) as T);

  /// Insert an element
  OptionSet<T> insert(OptionSet<T> element) => union(element);

  /// Remove an element
  OptionSet<T> remove(OptionSet<T> element) => subtracting(element);

  /// Toggle an element
  OptionSet<T> toggle(OptionSet<T> element) => symmetricDifference(element);

  /// Create a new instance with the given raw value
  OptionSet<T> create(T rawValue);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OptionSet<T> &&
          runtimeType == other.runtimeType &&
          rawValue == other.rawValue;

  @override
  int get hashCode => rawValue.hashCode;

  @override
  String toString() => 'OptionSet($rawValue)';
}