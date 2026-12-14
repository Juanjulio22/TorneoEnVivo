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

SET @has_tournament_courts = (
  SELECT COUNT(*) FROM information_schema.columns
   WHERE table_schema = DATABASE() AND table_name = 'tournaments' AND column_name = 'tournament_courts'
);
SET @migration_sql = IF(
  @has_tournament_courts = 0,
  'ALTER TABLE tournaments ADD COLUMN tournament_courts JSON NULL AFTER tournament_days',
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

SET @has_match_leg_number = (
  SELECT COUNT(*) FROM information_schema.columns
   WHERE table_schema = DATABASE() AND table_name = 'matches' AND column_name = 'leg_number'
);
SET @migration_sql = IF(
  @has_match_leg_number = 0,
  'ALTER TABLE matches ADD COLUMN leg_number TINYINT UNSIGNED NOT NULL DEFAULT 1 AFTER round',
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

-- Asigna un orden estable a las filas antiguas sin asignar y leer la misma variable dentro del UPDATE.
SET @schedule_order_offset = (SELECT COALESCE(MAX(schedule_order), 0) FROM matches);
SET @schedule_safe_updates = @@SQL_SAFE_UPDATES;
DROP TEMPORARY TABLE IF EXISTS tmp_match_schedule_order;
CREATE TEMPORARY TABLE tmp_match_schedule_order (
  sequence_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  match_id VARCHAR(80) NOT NULL,
  PRIMARY KEY (sequence_id),
  UNIQUE KEY uq_tmp_match_schedule_order_match (match_id)
) ENGINE=InnoDB;
INSERT INTO tmp_match_schedule_order (match_id)
SELECT id
  FROM matches
 WHERE schedule_order = 0
 ORDER BY tournament_id, scheduled_date IS NULL, scheduled_date, scheduled_time, id;
SET SQL_SAFE_UPDATES = 0;
UPDATE matches AS m
JOIN tmp_match_schedule_order AS ordered_matches
  ON CAST(ordered_matches.match_id AS BINARY) = CAST(m.id AS BINARY)
   SET m.schedule_order = @schedule_order_offset + ordered_matches.sequence_id
 WHERE m.schedule_order = 0;
SET SQL_SAFE_UPDATES = @schedule_safe_updates;
DROP TEMPORARY TABLE IF EXISTS tmp_match_schedule_order;

-- Identifica como vuelta el segundo partido de cada pareja de ida y vuelta ya programada.
SET @leg_safe_updates = @@SQL_SAFE_UPDATES;
SET SQL_SAFE_UPDATES = 0;
UPDATE matches AS return_leg
JOIN matches AS first_leg
  ON first_leg.tournament_id = return_leg.tournament_id
 AND first_leg.team_a_id = return_leg.team_b_id
 AND first_leg.team_b_id = return_leg.team_a_id
 AND first_leg.round = 'group'
 AND first_leg.id LIKE 'grp-%'
 AND return_leg.id LIKE 'grp-%'
 AND (first_leg.schedule_order < return_leg.schedule_order
      OR (first_leg.schedule_order = return_leg.schedule_order AND first_leg.id < return_leg.id))
   SET return_leg.leg_number = 2
 WHERE return_leg.round = 'group'
   AND return_leg.leg_number <> 2;
SET SQL_SAFE_UPDATES = @leg_safe_updates;
