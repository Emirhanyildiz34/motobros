class Env {
  const Env._();

  static const appwriteEndpoint = String.fromEnvironment(
    'APPWRITE_ENDPOINT',
    defaultValue: 'https://fra.cloud.appwrite.io/v1',
  );

  static const appwriteProjectId = String.fromEnvironment(
    'APPWRITE_PROJECT_ID',
    defaultValue: '6b0b0fec000b48b1e518',
  );

  static const appwriteDatabaseId = String.fromEnvironment(
    'APPWRITE_DATABASE_ID',
    defaultValue: 'motobros_db',
  );

  static const appwriteStorageBucketId = String.fromEnvironment(
    'APPWRITE_STORAGE_BUCKET_ID',
    defaultValue: 'media',
  );

  static bool get isConfigured =>
      appwriteEndpoint.isNotEmpty && appwriteProjectId.isNotEmpty;
}
