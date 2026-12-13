-- Allow Manufacturers to upload/update/delete profile photos for Distributors and Carpenters in their network

DROP POLICY IF EXISTS "profile_photos_user_insert" ON storage.objects;
CREATE POLICY "profile_photos_user_insert"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'profile-photos'
    AND (
      (storage.foldername(name))[1] = (select auth.uid())::text
      OR (
        (storage.foldername(name))[1] ~ '^[0-9a-fA-F-]{36}$'
        AND public.is_manufacturer_of_user(((storage.foldername(name))[1])::uuid)
      )
    )
  );

DROP POLICY IF EXISTS "profile_photos_user_update" ON storage.objects;
CREATE POLICY "profile_photos_user_update"
  ON storage.objects FOR UPDATE TO authenticated
  USING (
    bucket_id = 'profile-photos'
    AND (
      (storage.foldername(name))[1] = (select auth.uid())::text
      OR (
        (storage.foldername(name))[1] ~ '^[0-9a-fA-F-]{36}$'
        AND public.is_manufacturer_of_user(((storage.foldername(name))[1])::uuid)
      )
    )
  )
  WITH CHECK (
    bucket_id = 'profile-photos'
    AND (
      (storage.foldername(name))[1] = (select auth.uid())::text
      OR (
        (storage.foldername(name))[1] ~ '^[0-9a-fA-F-]{36}$'
        AND public.is_manufacturer_of_user(((storage.foldername(name))[1])::uuid)
      )
    )
  );

DROP POLICY IF EXISTS "profile_photos_user_delete" ON storage.objects;
CREATE POLICY "profile_photos_user_delete"
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'profile-photos'
    AND (
      (storage.foldername(name))[1] = (select auth.uid())::text
      OR (
        (storage.foldername(name))[1] ~ '^[0-9a-fA-F-]{36}$'
        AND public.is_manufacturer_of_user(((storage.foldername(name))[1])::uuid)
      )
    )
  );
