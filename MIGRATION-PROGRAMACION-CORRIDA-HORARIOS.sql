-- Actualiza la programación de turnos y horarios sin borrar partidos ni marcadores.
SET @has_schedule_start_time = (
  SELECT COUNT(*) FROM information_schema.columns
   WHERE table_schema = DATABASE() AND table_name = 'tournaments' AND column_name = 'schedule_start_time'
);
SET @migration_sql = IF(
  @has_schedule_start_time = 0,
  'ALTER TABLE tournaments ADD COLUMN schedule_start_time TIME NOT NULL DEFAULT ''08:00'' AFTER schedule_mode',
  'SELECT 1'
);
PREPARE migration_stmt FROM @migration_sql;
EXECUTE migration_stmt;
DEALLOCATE PREPARE migration_stmt;

SET @has_schedule_order = (
  SELECT COUNT(*) FROM information_schema.columns
   WHERE table_schema = DATABASE() AND table_name = 'matches' AND column_name = 'schedule_order'
);
SET @migration_sql = IF(
  @has_schedule_order = 0,
  'ALTER TABLE matches ADD COLUMN schedule_order BIGINT UNSIGNED NOT NULL DEFAULT 0 AFTER status_override',
  'SELECT 1'
);
PREPARE migration_stmt FROM @migration_sql;
EXECUTE migration_stmt;
DEALLOCATE PREPARE migration_stmt;

SET @has_schedule_time_override = (
  SELECT COUNT(*) FROM information_schema.columns
   WHERE table_schema = DATABASE() AND table_name = 'matches' AND column_name = 'schedule_time_override'
);
SET @migration_sql = IF(
  @has_schedule_time_override = 0,
  'ALTER TABLE matches ADD COLUMN schedule_time_override BOOLEAN NOT NULL DEFAULT FALSE AFTER schedule_order',
  'SELECT 1'
);
PREPARE migration_stmt FROM @migration_sql;
EXECUTE migration_stmt;
DEALLOCATE PREPARE migration_stmt;

SET @has_court_order_index = (
  SELECT COUNT(*) FROM information_schema.statistics
   WHERE table_schema = DATABASE() AND table_name = 'matches' AND index_name = 'ix_matches_tournament_court_order'
);
SET @migration_sql = IF(
  @has_court_order_index = 0,
  'ALTER TABLE matches ADD INDEX ix_matches_tournament_court_order (tournament_id, court, scheduled_date, schedule_order)',
  'SELECT 1'
);
PREPARE migration_stmt FROM @migration_sql;
EXECUTE migration_stmt;
DEALLOCATE PREPARE migration_stmt;

SET @schedule_order_counter = (SELECT COALESCE(MAX(schedule_order), 0) FROM matches);
UPDATE matches
   SET schedule_order = (@schedule_order_counter := @schedule_order_counter + 1)
 WHERE schedule_order = 0
 ORDER BY tournament_id, scheduled_date IS NULL, scheduled_date, scheduled_time, id;
