-- 1. Write a query that returns the number of records in the City table.
SELECT COUNT(*) AS cityCount
FROM City;


-- 2. Write a query that returns the plans—their names and prices—from the Plan table that include an internet data plan.
SELECT 
    p.planName,
    p.price
FROM [Plan] p
WHERE p.internetDataPlanID IS NOT NULL;


-- 3. Extend the result set using the InternetDataPlan and MobileNetworkOperator tables with:
--   - the internet data plan name;
--   - the included data allowance in MB;
--   - the internet data plan price;
--   - the corresponding mobile network operator name.
SELECT 
    p.planName,
    p.price AS planPrice,
    idp.internetDataPlanName,
    idp.dataAllowanceMB,
    idp.price AS internetDataPlanPrice,
    mno.operatorName
FROM [Plan] p
INNER JOIN InternetDataPlan idp ON p.internetDataPlanID = idp.internetDataPlanID
INNER JOIN MobileNetworkOperator mno ON p.operatorID = mno.operatorID;


-- 4. Write a query that returns all mobile network operators—their names—and the plans they offer—their names and prices—that include at least 100 free minutes for calls within the Lithuanian network.
SELECT 
    mno.operatorName,
    q.planName,
    q.price
FROM MobileNetworkOperator mno
LEFT JOIN (
    SELECT DISTINCT
        p.operatorID,
        p.planName,
        p.price
    FROM [Plan] p
    INNER JOIN PlanBundle pb ON p.planID = pb.planID
    INNER JOIN Service s ON pb.serviceID = s.serviceID
    LEFT JOIN Discount d ON pb.bundleID = d.bundleID
    WHERE s.serviceName LIKE 'Skambu%Lietuvos%'
      AND ((d.quantity >= 100 AND d.price = 0) OR pb.price = 0)
) q ON mno.operatorID = q.operatorID;

-- 5. Write a query that returns a summary showing the number of users in each city.
SELECT 
    c.cityName,
    COUNT(pe.personID) AS userCount
FROM City c
LEFT JOIN Person pe ON c.cityID = pe.cityID
GROUP BY c.cityID, c.cityName
ORDER BY userCount DESC;


-- 6. Write a query that returns the cities with no users.
SELECT 
    c.cityName
FROM City c
LEFT JOIN Person pe ON c.cityID = pe.cityID
WHERE pe.personID IS NULL;


-- 7. Write queries that calculate the average number of users per city:
--   - excluding cities with no users;
--   - including cities with no users.
SELECT AVG(CAST(userCount AS DECIMAL(10, 2))) AS avgUsersExcludingEmptyCities
FROM (
    SELECT 
        c.cityID,
        COUNT(pe.personID) AS userCount
    FROM City c
    INNER JOIN Person pe ON c.cityID = pe.cityID
    GROUP BY c.cityID
) AS ActiveCityCounts;

SELECT AVG(CAST(userCount AS DECIMAL(10, 2))) AS avgUsersIncludingEmptyCities
FROM (
    SELECT 
        c.cityID,
        COUNT(pe.personID) AS userCount
    FROM City c
    LEFT JOIN Person pe ON c.cityID = pe.cityID
    GROUP BY c.cityID
) AS AllCityCounts;


-- 8. Write a query that returns the name of the operator offering the largest number of plans. If several operators offer the same maximum number of plans, return all of them.
WITH OperatorPlanCounts AS (
    SELECT 
        mno.operatorName,
        RANK() OVER (ORDER BY COUNT(p.planID) DESC) AS rnk
    FROM MobileNetworkOperator mno
    LEFT JOIN [Plan] p ON mno.operatorID = p.operatorID
    GROUP BY mno.operatorID, mno.operatorName
)
SELECT operatorName
FROM OperatorPlanCounts
WHERE rnk = 1;


-- 9. Write a query that returns a list of people who subscribed to any plan between January 3, 2025 and January 10, 2025, inclusive.
-- The result must include:
--   - the person’s first name;
--   - the person’s last name;
--   - the plan name;
--   - the contract start date.
SELECT 
    pe.firstName,
    pe.lastName,
    p.planName,
    s.contractStartDate
FROM Person pe
INNER JOIN Subscriber s ON pe.personID = s.personID
INNER JOIN [Plan] p ON s.planID = p.planID
WHERE s.contractStartDate BETWEEN '2025-01-03' AND '2025-01-10';


-- 10. Write a query that calculates the average price of the plans offered by each operator.
-- The result must include:
--   - the operator name;
--   - the average plan price.
-- Sort the results by the average price in descending order.
SELECT 
    mno.operatorName,
    ROUND(AVG(p.price), 2) AS averagePlanPrice
FROM MobileNetworkOperator mno
LEFT JOIN [Plan] p ON mno.operatorID = p.operatorID
GROUP BY mno.operatorID, mno.operatorName
ORDER BY COALESCE(ROUND(AVG(p.price), 2), -1) DESC;


-- 11. Write a query that determines how many additional services are provided by each operator.
-- The result must include:
--   - the operator name;
--   - the number of additional services.
SELECT 
    mno.operatorName,
    COUNT(oas.operatorAdditionalServiceID) AS additionalServiceCount
FROM MobileNetworkOperator mno
LEFT JOIN OperatorAdditionalService oas ON mno.operatorID = oas.operatorID
GROUP BY mno.operatorID, mno.operatorName
ORDER BY additionalServiceCount DESC;
