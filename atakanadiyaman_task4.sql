-- 1. In the Subscriber table, add a new column named discount with the data type DECIMAL(3,2), the NOT NULL constraint, and a default value of 0.00.
ALTER TABLE Subscriber
ADD discount DECIMAL(3, 2) NOT NULL DEFAULT 0.00;


-- 2. In the Person table, add a new column named email with the data type VARCHAR(50).
-- This column must allow NULL values.
ALTER TABLE Person
ADD email VARCHAR(50) NULL;


-- 3. Create a new table named Domain with the following columns:
--   - domainID – INT, with the IDENTITY property;
--   - domainName – VARCHAR(15).
CREATE TABLE Domain (
    domainID INT IDENTITY(1, 1) PRIMARY KEY,
    domainName VARCHAR(15) NOT NULL
);


-- 4. Insert the following records into the Domain table: gmail.com, yahoo.com, hotmail.com, and eif.viko.lt.
INSERT INTO Domain (domainName)
VALUES
    ('gmail.com'),
    ('yahoo.com'),
    ('hotmail.com'),
    ('eif.viko.lt');


-- 5. Update the records in the Person table by assigning an email address to each person.
-- The email address must follow this format: firstname.lastname@domain. The domain must be randomly selected from the Domain table.
UPDATE p
SET p.email = LOWER(CONCAT(p.firstName, '.', p.lastName, '@', d.domainName))
FROM Person p
CROSS APPLY (
    SELECT TOP (1) domainName
    FROM Domain
    ORDER BY CHECKSUM(NEWID(), p.personID)
) d;


-- 6. Create a new table named MobilePhone with the following columns:
--   - mobTelID – INT;
--   - manufacturer – VARCHAR(15);
--   - model – VARCHAR(30);
--   - price – FLOAT;
--   - monthlyPrice – FLOAT.
-- 7. The mobTelID column must use the IDENTITY property.
CREATE TABLE MobilePhone (
    mobTelID INT IDENTITY(1, 1) PRIMARY KEY,
    manufacturer VARCHAR(15),
    model VARCHAR(30),
    price FLOAT,
    monthlyPrice FLOAT
);


-- 8. In the Subscriber table, add a new column named mobTelID with the data type INT.
ALTER TABLE Subscriber
ADD mobTelID INT NULL;


-- 9. Create a foreign key relationship between the mobTelID column in the Subscriber table and the mobTelID column in the MobilePhone table.
ALTER TABLE Subscriber
ADD CONSTRAINT FK_Subscriber_MobilePhone
FOREIGN KEY (mobTelID) REFERENCES MobilePhone(mobTelID);


-- 10. Import data from a .txt file into the MobilePhone table using the BULK INSERT statement.
BULK INSERT MobilePhone
FROM '/var/opt/mssql/data/mobile-phones.txt'
WITH (
    FIELDTERMINATOR = ',',
    ROWTERMINATOR = '\n',
    FIRSTROW = 2
);


-- 11. Update the records in the Subscriber table by assigning values to the mobTelID column.
-- Only subscribers whose contract end date is NULL have purchased a mobile phone. Assign a randomly selected mobile phone to each of these subscribers.
UPDATE s
SET s.mobTelID = mp.mobTelID
FROM Subscriber s
CROSS APPLY (
    SELECT TOP (1) mobTelID
    FROM MobilePhone
    ORDER BY CHECKSUM(NEWID(), s.subscriberID)
) mp
WHERE s.contractEndDate IS NULL;


