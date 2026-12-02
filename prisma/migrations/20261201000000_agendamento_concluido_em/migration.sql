ALTER TABLE `agendamentos`
    ADD COLUMN `concluidoEm` DATETIME(3) NULL;

UPDATE `agendamentos`
SET `concluidoEm` = `inicio`
WHERE `status` = 'CONCLUIDO';