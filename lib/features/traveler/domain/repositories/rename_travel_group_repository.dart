abstract interface class RenameTravelGroupRepository {
  Future<({int groupId, String name})> renameTravelGroup({
    required int groupId,
    required String name,
  });
}
